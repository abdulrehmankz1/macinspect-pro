import AppKit
import SwiftUI

/// Full-screen test patterns, in presentation order.
enum DisplayPattern: Int, CaseIterable, Identifiable {
    case black, white, red, green, blue, gray50, gradient, checkerboard, retentionGray, darkUniformity, brightnessRange, flicker

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .black: "Black"
        case .white: "White"
        case .red: "Red"
        case .green: "Green"
        case .blue: "Blue"
        case .gray50: "50% Gray"
        case .gradient: "Gradients"
        case .checkerboard: "Checkerboard (retention)"
        case .retentionGray: "Gray (ghosting check)"
        case .darkUniformity: "Dark Gray (uniformity)"
        case .brightnessRange: "Brightness Range"
        case .flicker: "Flicker Inspection"
        }
    }

    var hint: String {
        switch self {
        case .black: "Look for lit (stuck) pixels and light leaking at the edges."
        case .white: "Look for dark (dead) pixels, dust under the panel and yellow tint."
        case .red, .green, .blue: "Look for pixels that do not match the field color."
        case .gray50: "Look for blotches, tint shifts and pressure marks."
        case .gradient: "Ramps should be smooth; visible steps mean banding."
        case .checkerboard: "Keep looking at the pattern; the screen turns gray automatically."
        case .retentionGray: "Look for a faint checkerboard ghost; it should fade within seconds."
        case .darkUniformity: "Dim the room. Look for bright clouds or glow along the edges."
        case .brightnessRange: "Change brightness from minimum to maximum; every step should stay visible."
        case .flicker: "Follow the guidance on screen. Nothing on this screen flashes."
        }
    }
}

/// Shows test patterns in a borderless full-screen window with keyboard navigation.
@MainActor
final class DisplayPatternPresenter: NSObject, ObservableObject {
    @Published private(set) var pattern: DisplayPattern = .black
    @Published private(set) var isPresenting = false
    @Published private(set) var isHintVisible = true
    @Published private(set) var retentionRemaining = 0
    @Published private(set) var visitedPatterns: Set<DisplayPattern> = []
    @Published private(set) var completedRetentionSeconds: Int?
    @Published private(set) var screenDescription: String?
    @Published var retentionSeconds = 30

    private var window: NSWindow?
    private var eventMonitor: Any?
    private var hintTask: Task<Void, Never>?
    private var retentionTask: Task<Void, Never>?
    private var isCursorHidden = false

    func present(startingAt start: DisplayPattern = .black) {
        guard window == nil, let screen = Self.preferredScreen() else { return }
        let window = PatternWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .screenSaver
        window.backgroundColor = .black
        window.hasShadow = false
        window.acceptsMouseMovedEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.contentView = NSHostingView(rootView: DisplayPatternCanvas(presenter: self))
        window.setFrame(screen.frame, display: true)
        self.window = window
        screenDescription = "\(screen.localizedName) (\(screen.inspectorPixelSize))"

        isPresenting = true
        show(start)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        if !isCursorHidden {
            NSCursor.hide()
            isCursorHidden = true
        }
        installEventMonitor()
        NotificationCenter.default.addObserver(
            self, selector: #selector(applicationResignedActive(_:)),
            name: NSApplication.didResignActiveNotification, object: nil
        )
    }

    func dismiss() {
        guard isPresenting else { return }
        isPresenting = false
        NotificationCenter.default.removeObserver(self, name: NSApplication.didResignActiveNotification, object: nil)
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
        hintTask?.cancel()
        retentionTask?.cancel()
        retentionRemaining = 0
        if isCursorHidden {
            NSCursor.unhide()
            isCursorHidden = false
        }
        window?.orderOut(nil)
        window?.close()
        window = nil
    }

    func next() {
        guard let nextPattern = DisplayPattern(rawValue: pattern.rawValue + 1) else {
            dismiss()
            return
        }
        show(nextPattern)
    }

    func previous() {
        guard let previousPattern = DisplayPattern(rawValue: pattern.rawValue - 1) else { return }
        show(previousPattern)
    }

    private func show(_ newPattern: DisplayPattern) {
        pattern = newPattern
        visitedPatterns.insert(newPattern)
        revealHint()
        retentionTask?.cancel()
        retentionRemaining = 0
        if newPattern == .checkerboard { startRetentionCountdown() }
    }

    private func startRetentionCountdown() {
        let total = max(5, retentionSeconds)
        retentionRemaining = total
        retentionTask = Task { @MainActor [weak self] in
            for remaining in stride(from: total - 1, through: 0, by: -1) {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled, let self else { return }
                self.retentionRemaining = remaining
            }
            guard !Task.isCancelled, let self else { return }
            self.completedRetentionSeconds = total
            self.show(.retentionGray)
        }
    }

    private func revealHint() {
        isHintVisible = true
        hintTask?.cancel()
        hintTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            guard !Task.isCancelled else { return }
            self?.isHintVisible = false
        }
    }

    private func installEventMonitor() {
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .mouseMoved]) { [weak self] event in
            let input = PatternInput(event)
            let consumed = MainActor.assumeIsolated { self?.handle(input) ?? false }
            return consumed ? nil : event
        }
    }

    private func handle(_ input: PatternInput) -> Bool {
        guard isPresenting else { return false }
        switch input {
        case .key(53): dismiss()
        case .key(123), .key(126): previous()
        case .key(124), .key(125), .key(49), .key(36): next()
        case .key: revealHint()
        case .click: next()
        case .pointerMoved:
            revealHint()
            return false
        }
        return true
    }

    @objc private func applicationResignedActive(_ notification: Notification) {
        dismiss()
    }

    private static func preferredScreen() -> NSScreen? {
        let screens = NSScreen.screens
        if let builtIn = screens.first(where: { $0.inspectorIsBuiltIn }) { return builtIn }
        return NSApp.keyWindow?.screen ?? NSApp.mainWindow?.screen ?? NSScreen.main ?? screens.first
    }
}

private enum PatternInput: Sendable {
    case key(UInt16)
    case click
    case pointerMoved

    init(_ event: NSEvent) {
        switch event.type {
        case .keyDown: self = .key(event.keyCode)
        case .leftMouseDown: self = .click
        default: self = .pointerMoved
        }
    }
}

private final class PatternWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Content of the full-screen window.
private struct DisplayPatternCanvas: View {
    @ObservedObject var presenter: DisplayPatternPresenter

    var body: some View {
        ZStack {
            DisplayPatternFill(pattern: presenter.pattern)
            if presenter.pattern == .flicker {
                FlickerGuidancePanel()
            }
            VStack(spacing: Spacing.sm) {
                Spacer()
                if presenter.pattern == .checkerboard, presenter.retentionRemaining > 0 {
                    Text("Gray screen in \(presenter.retentionRemaining) s")
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundColor(.white)
                        .padding(.horizontal, Spacing.md)
                        .padding(.vertical, Spacing.xs)
                        .background(Color.black.opacity(0.7), in: Capsule())
                }
                hint
                    .opacity(presenter.isHintVisible ? 1 : 0)
                    .animation(.easeInOut(duration: 0.4), value: presenter.isHintVisible)
            }
            .padding(.bottom, Spacing.xxl)
        }
        .ignoresSafeArea()
    }

    private var hint: some View {
        VStack(spacing: Spacing.xs) {
            Text("\(presenter.pattern.rawValue + 1)/\(DisplayPattern.allCases.count)  \(presenter.pattern.title)")
                .font(.system(size: 13, weight: .semibold))
            Text(presenter.pattern.hint).font(.system(size: 12))
            Text("← → or Space to navigate · Esc to exit")
                .font(.system(size: 11))
                .foregroundColor(Color.white.opacity(0.7))
        }
        .foregroundColor(.white)
        .multilineTextAlignment(.center)
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .frame(maxWidth: 520)
    }
}

private struct DisplayPatternFill: View {
    let pattern: DisplayPattern

    var body: some View {
        switch pattern {
        case .black: Color.black
        case .white: Color.white
        case .red: Color(red: 1, green: 0, blue: 0)
        case .green: Color(red: 0, green: 1, blue: 0)
        case .blue: Color(red: 0, green: 0, blue: 1)
        case .gray50, .retentionGray, .flicker: Color(white: 0.5)
        case .gradient: GradientRamps()
        case .checkerboard: CheckerboardPattern()
        case .darkUniformity: Color(white: 0.06)
        case .brightnessRange: BrightnessRangeSweep()
        }
    }
}

private struct GradientRamps: View {
    private let ramps: [Color] = [.white, Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 1, blue: 0), Color(red: 0, green: 0, blue: 1)]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<ramps.count, id: \.self) { index in
                LinearGradient(gradient: Gradient(colors: [.black, ramps[index]]), startPoint: .leading, endPoint: .trailing)
            }
        }
    }
}

private struct CheckerboardPattern: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            let cell: CGFloat = 48
            let columns = Int((size.width / cell).rounded(.up))
            let rows = Int((size.height / cell).rounded(.up))
            var squares = Path()
            for row in 0..<rows {
                for column in 0..<columns where (row + column).isMultiple(of: 2) {
                    squares.addRect(CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell))
                }
            }
            context.fill(squares, with: .color(.white))
        }
    }
}

/// 16-step gray wedge with a slowly gliding marker; no flashing.
private struct BrightnessRangeSweep: View {
    private let steps = 16
    private let period: Double = 16

    var body: some View {
        TimelineView(.animation) { timeline in
            GeometryReader { geometry in
                let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
                let progress = (1 - cos(phase * 2 * Double.pi)) / 2
                let stepWidth = geometry.size.width / CGFloat(steps)
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ForEach(0..<steps, id: \.self) { index in
                            Color(white: Double(index) / Double(steps - 1))
                        }
                    }
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Color(red: 1, green: 0.55, blue: 0), lineWidth: 3)
                        .frame(width: stepWidth, height: geometry.size.height * 0.6)
                        .offset(x: CGFloat(progress) * (geometry.size.width - stepWidth), y: geometry.size.height * 0.2)
                }
            }
        }
    }
}

private struct FlickerGuidancePanel: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("Flicker inspection").font(.title3.weight(.semibold))
            InteractiveStepList(steps: [
                "Lower the display brightness to about 25–50%.",
                "Look at this steady gray field and move your eyes quickly across it; note any shimmer or strobing.",
                "Point a phone camera at the screen, ideally in slow-motion video. Rolling dark bands indicate PWM dimming.",
                "Repeat at minimum brightness. Some panels dim with PWM by design; record WARNING only if flicker is visible or uncomfortable."
            ])
        }
        .foregroundColor(.white)
        .padding(Spacing.xl)
        .frame(maxWidth: 560)
        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}
