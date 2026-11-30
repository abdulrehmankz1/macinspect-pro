import AppKit

/// Per-key activity captured while the keyboard test is running.
struct KeyActivity: Equatable, Sendable {
    var pressCount = 0
    var autoRepeatCount = 0
    var chatterCount = 0
    var isDown = false
    var downSince: Date?
    var lastPressTimestamp: TimeInterval?
    var stuckDetected = false
    /// Another key was pressed while this modifier was held (normal chord use, not a stuck modifier).
    var usedInChord = false
}

/// Captures every key event through a local monitor and swallows it so shortcuts like ⌘Q/⌘W cannot act.
@MainActor
final class KeyboardCaptureModel: ObservableObject {
    static let chatterThreshold: TimeInterval = 0.040
    static let stuckThreshold: TimeInterval = 2

    @Published private(set) var isCapturing = false
    @Published private(set) var activity: [UInt16: KeyActivity] = [:]
    @Published private(set) var untestable: Set<UInt16> = []
    @Published private(set) var lastKeyCode: UInt16?

    private var monitor: Any?
    private var watchdog: Task<Void, Never>?
    private var resignObserver: NSObjectProtocol?
    /// Holding Esc this long ends capture, so keyboard-only users are never trapped.
    static let escapeHoldSeconds: TimeInterval = 2

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            if let captured = CapturedKeyEvent(event) {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.handle(captured)
                }
            }
            return nil
        }
        isCapturing = true
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        watchdog = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard let self else { return }
                if self.isEscapeHeldLongEnough() { self.stop(); return }
                self.detectStuckKeys()
            }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
        watchdog?.cancel()
        watchdog = nil
        isCapturing = false
        for code in activity.keys {
            activity[code]?.isDown = false
            activity[code]?.downSince = nil
        }
    }

    private func isEscapeHeldLongEnough() -> Bool {
        guard let escape = activity[53], escape.isDown, let since = escape.downSince else { return false }
        return Date().timeIntervalSince(since) >= Self.escapeHoldSeconds
    }

    func reset() {
        activity.removeAll()
        untestable.removeAll()
        lastKeyCode = nil
    }

    func toggleUntestable(_ keyCode: UInt16) {
        guard (activity[keyCode]?.pressCount ?? 0) == 0 else { return }
        if untestable.contains(keyCode) { untestable.remove(keyCode) } else { untestable.insert(keyCode) }
    }

    func isRegistered(_ keyCode: UInt16) -> Bool { (activity[keyCode]?.pressCount ?? 0) > 0 }

    var totalAutoRepeats: Int { activity.values.reduce(0) { $0 + $1.autoRepeatCount } }
    var chatterKeys: [UInt16] { activity.filter { $0.value.chatterCount > 0 }.map { $0.key }.sorted() }
    var stuckKeys: [UInt16] { activity.filter { $0.value.stuckDetected }.map { $0.key }.sorted() }
    var heldKeys: [UInt16] { activity.filter { $0.value.isDown }.map { $0.key }.sorted() }

    private func handle(_ event: CapturedKeyEvent) {
        lastKeyCode = event.keyCode
        switch event.phase {
        case .down(let isRepeat):
            if isRepeat {
                activity[event.keyCode, default: KeyActivity()].autoRepeatCount += 1
            } else {
                registerPress(event.keyCode, timestamp: event.timestamp)
                markHeldModifiersAsChord()
            }
        case .up:
            release(event.keyCode)
        case .flagsChanged(let rawFlags):
            if event.keyCode == MacKeyboardLayout.capsLockKeyCode {
                registerPress(event.keyCode, timestamp: event.timestamp)
                release(event.keyCode)
            } else if let mask = MacKeyboardLayout.modifierMasks[event.keyCode] {
                let isDown = rawFlags & mask != 0
                let wasDown = activity[event.keyCode]?.isDown ?? false
                if isDown, !wasDown {
                    registerPress(event.keyCode, timestamp: event.timestamp)
                } else if !isDown {
                    release(event.keyCode)
                }
            }
        }
    }

    private func registerPress(_ keyCode: UInt16, timestamp: TimeInterval) {
        var entry = activity[keyCode, default: KeyActivity()]
        if let last = entry.lastPressTimestamp, timestamp - last < Self.chatterThreshold {
            entry.chatterCount += 1
        }
        entry.pressCount += 1
        entry.lastPressTimestamp = timestamp
        entry.isDown = true
        entry.downSince = Date()
        entry.usedInChord = false
        activity[keyCode] = entry
        untestable.remove(keyCode)
    }

    private func release(_ keyCode: UInt16) {
        activity[keyCode]?.isDown = false
        activity[keyCode]?.downSince = nil
    }

    private func markHeldModifiersAsChord() {
        for code in MacKeyboardLayout.modifierMasks.keys where activity[code]?.isDown == true {
            activity[code]?.usedInChord = true
        }
    }

    private func detectStuckKeys() {
        let now = Date()
        for (code, entry) in activity where entry.isDown && !entry.stuckDetected {
            guard let since = entry.downSince, now.timeIntervalSince(since) > Self.stuckThreshold else { continue }
            let isModifier = MacKeyboardLayout.modifierMasks[code] != nil
            if !isModifier || !entry.usedInChord {
                activity[code]?.stuckDetected = true
            }
        }
    }
}

/// Sendable copy of the parts of an NSEvent the model needs.
private struct CapturedKeyEvent: Sendable {
    enum Phase: Sendable {
        case down(isRepeat: Bool)
        case up
        case flagsChanged(rawFlags: UInt)
    }

    let keyCode: UInt16
    let phase: Phase
    let timestamp: TimeInterval

    init?(_ event: NSEvent) {
        switch event.type {
        case .keyDown: phase = .down(isRepeat: event.isARepeat)
        case .keyUp: phase = .up
        case .flagsChanged: phase = .flagsChanged(rawFlags: event.modifierFlags.rawValue)
        default: return nil
        }
        keyCode = event.keyCode
        timestamp = event.timestamp
    }
}
