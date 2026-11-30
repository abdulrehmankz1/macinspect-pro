import SwiftUI
import MacInspectKit

/// Key-by-key keyboard test with stuck-key and chatter detection.
struct KeyboardTestView: View {
    @EnvironmentObject private var store: InspectionStore
    @StateObject private var capture = KeyboardCaptureModel()
    @State private var layout: KeyboardLayoutKind = .ansi
    @State private var functionRow: FunctionRowChoice = .automatic
    @State private var isMarkingUntestable = false
    @State private var confirmedManualItems: [String: Bool] = [:]

    init() {}

    private let keyUnit: CGFloat = 40
    private let keySpacing: CGFloat = 4

    var body: some View {
        InteractiveTestPage(
            title: "Keyboard Test",
            systemImage: "keyboard",
            subtitle: "Press every key once. The app counts each press, highlights tested keys and flags keys that stick or double-type (common on 2016–2019 butterfly keyboards)."
        ) {
            captureCard
            InspectorCard(title: "Keyboard", systemImage: "keyboard", status: nil) {
                keyboard
                legend
            }
            diagnosticsCard
            manualChecksCard
            InspectorCard(title: ManualTestID.keyboardKeys.title, systemImage: "checklist") {
                ManualVerdictBar(
                    test: .keyboardKeys,
                    evidence: keyEvidence,
                    passEnabled: keysComplete,
                    passRequirement: "Pass unlocks when every key has registered, or you have marked the remaining keys as untestable (\(remainingCount) left)."
                )
            }
            backlightCard
        }
        .onDisappear { capture.stop() }
    }

    // MARK: Derived state

    private var hasTouchBar: Bool {
        switch functionRow {
        case .automatic: store.modelSpec?.hasTouchBar ?? false
        case .physical: false
        case .touchBar: true
        }
    }

    private var requiredCaps: [KeyCap] {
        MacKeyboardLayout.allMainCaps(layout) + (hasTouchBar ? [] : MacKeyboardLayout.functionRow)
    }

    private var registeredCount: Int { requiredCaps.filter { capture.isRegistered($0.keyCode) }.count }

    private var untestableCodes: [UInt16] {
        requiredCaps.map(\.keyCode).filter { !capture.isRegistered($0) && capture.untestable.contains($0) }
    }

    private var remainingCount: Int { requiredCaps.count - registeredCount - untestableCodes.count }
    private var keysComplete: Bool { remainingCount == 0 }

    private var manualItems: [String] {
        var items: [String]
        if hasTouchBar {
            items = [
                "Touch Bar lights up and responds to taps across its full width",
                "Esc on the Touch Bar responds",
                "Holding fn shows F1–F12 on the Touch Bar and they respond",
                "Control Strip brightness and volume controls work"
            ]
        } else {
            items = [
                "Brightness keys (F1, F2) change display brightness",
                "Mission Control and Spotlight/Launchpad keys (F3, F4)",
                "F5 and F6 (keyboard backlight, Dictation or Focus, depending on model)",
                "Media keys F7–F9 (previous, play/pause, next)",
                "Mute and volume keys (F10–F12)"
            ]
        }
        if store.modelSpec?.hasTouchID ?? true {
            items.append("Touch ID reads a fingerprint (System Settings › Touch ID & Password)")
        }
        items.append("Power button sleeps and wakes the Mac")
        return items
    }

    private func name(_ keyCode: UInt16) -> String { MacKeyboardLayout.label(for: keyCode, layout: layout) }

    private var keyEvidence: [Evidence] {
        let chatter = capture.chatterKeys.map { "\(name($0)) ×\(capture.activity[$0]?.chatterCount ?? 0)" }
        let stuck = capture.stuckKeys.map(name)
        let untestable = untestableCodes.map(name)
        let confirmed = manualItems.filter { confirmedManualItems[$0] == true }
        return [
            Evidence("Layout", layout.title),
            Evidence("Function row", hasTouchBar ? "Touch Bar (checked manually)" : "Physical keys"),
            Evidence("Keys registered", "\(registeredCount)/\(requiredCaps.count)"),
            Evidence("Marked untestable by inspector", untestable.isEmpty ? "None" : untestable.joined(separator: ", ")),
            Evidence("Chatter (double-typing within 40 ms)", chatter.isEmpty ? "None detected" : chatter.joined(separator: ", ")),
            Evidence("Stuck or held over 2 s", stuck.isEmpty ? "None detected" : stuck.joined(separator: ", ")),
            Evidence("Auto-repeat events", "\(capture.totalAutoRepeats)"),
            Evidence("System keys confirmed manually", "\(confirmed.count)/\(manualItems.count)")
        ]
    }

    // MARK: Sections

    private var captureCard: some View {
        InspectorCard(title: "Key Capture", systemImage: "record.circle", status: nil) {
            HStack(spacing: Spacing.md) {
                Button {
                    if capture.isCapturing { capture.stop() } else { capture.start() }
                } label: {
                    Label(capture.isCapturing ? "Stop Capture" : "Start Capture", systemImage: capture.isCapturing ? "stop.fill" : "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(capture.isCapturing ? Color.red : Color.accentColor)
                .controlSize(.large)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(registeredCount)/\(requiredCaps.count) keys")
                        .font(.title3.weight(.semibold).monospacedDigit())
                    ProgressView(value: Double(registeredCount + untestableCodes.count), total: Double(max(requiredCaps.count, 1)))
                        .frame(maxWidth: 220)
                }
                Spacer()
                Picker("Layout", selection: $layout) {
                    ForEach(KeyboardLayoutKind.allCases) { Text($0.title).tag($0) }
                }
                .frame(maxWidth: 230)
                Picker("Function row", selection: $functionRow) {
                    ForEach(FunctionRowChoice.allCases) { Text($0.title).tag($0) }
                }
                .frame(maxWidth: 230)
            }
            if capture.isCapturing {
                InteractiveNotice(
                    message: "Capturing: every keystroke is intercepted, so shortcuts such as ⌘Q and ⌘W do nothing. Click Stop Capture or hold Esc for 2 seconds when finished (also needed to type notes).",
                    systemImage: "keyboard",
                    tint: .accentColor
                )
            }
            InteractiveStepList(steps: [
                "Click Start Capture, then press every key once, including modifiers on both sides and the arrow keys.",
                hasTouchBar
                    ? "Function keys are on the Touch Bar; check them in the list below."
                    : "Hold fn while pressing F1–F12; without fn the system handles brightness and media keys itself.",
                "Hold a key for over 2 seconds only if you want to test auto-repeat; long holds are listed for review.",
                "Keys the system intercepts can be marked untestable: turn on Mark Untestable and click them."
            ])
            HStack {
                Toggle("Mark Untestable (click unregistered keys)", isOn: $isMarkingUntestable)
                    .toggleStyle(.switch)
                Spacer()
                Button("Reset", role: .destructive) {
                    capture.reset()
                    confirmedManualItems.removeAll()
                }
            }
        }
    }

    private var keyboard: some View {
        VStack(alignment: .leading, spacing: keySpacing) {
            if hasTouchBar {
                touchBarStrip
            } else {
                HStack(spacing: keySpacing) {
                    ForEach(MacKeyboardLayout.functionRow) { cap in
                        keyView(cap, height: keyUnit * 0.65)
                    }
                    manualKey("Touch ID", width: 1, height: keyUnit * 0.65)
                }
            }
            ForEach(Array(MacKeyboardLayout.mainRows(layout).enumerated()), id: \.offset) { _, row in
                HStack(spacing: keySpacing) {
                    ForEach(row) { slot in
                        slotView(slot)
                    }
                }
            }
        }
        .padding(Spacing.md)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .frame(maxWidth: .infinity)
    }

    private var touchBarStrip: some View {
        HStack(spacing: keySpacing) {
            Text("Touch Bar: checked manually below")
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: keyWidth(13.5), height: keyUnit * 0.65)
                .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            manualKey("Touch ID", width: 1, height: keyUnit * 0.65)
        }
    }

    @ViewBuilder private func slotView(_ slot: KeySlot) -> some View {
        switch slot {
        case .key(let cap):
            keyView(cap, height: keyUnit)
        case .stacked(let top, let bottom):
            VStack(spacing: 2) {
                keyView(top, height: (keyUnit - 2) / 2)
                keyView(bottom, height: (keyUnit - 2) / 2)
            }
        case .gap(_, let width):
            Color.clear.frame(width: keyWidth(width), height: keyUnit)
        }
    }

    private func keyWidth(_ units: Double) -> CGFloat {
        CGFloat(units) * keyUnit + CGFloat(max(units - 1, 0)) * keySpacing
    }

    private func keyView(_ cap: KeyCap, height: CGFloat) -> some View {
        KeyCapView(
            label: cap.label,
            activity: capture.activity[cap.keyCode],
            isUntestable: capture.untestable.contains(cap.keyCode),
            isLastPressed: capture.lastKeyCode == cap.keyCode
        )
        .frame(width: keyWidth(cap.width), height: height)
        .contentShape(Rectangle())
        .onTapGesture {
            if isMarkingUntestable { capture.toggleUntestable(cap.keyCode) }
        }
        .accessibilityLabel(name(cap.keyCode))
        .accessibilityValue("Pressed \(capture.activity[cap.keyCode]?.pressCount ?? 0) times")
    }

    private func manualKey(_ label: String, width: Double, height: CGFloat) -> some View {
        Text(label)
            .font(.system(size: 9, weight: .medium))
            .foregroundColor(.secondary)
            .frame(width: keyWidth(width), height: height)
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
            )
            .help("Touch ID and the power button are checked manually.")
    }

    private var legend: some View {
        HStack(spacing: Spacing.lg) {
            legendItem("Registered", color: .green.opacity(0.3))
            legendItem("Held now", color: .accentColor)
            legendItem("Chatter", color: .orange.opacity(0.4))
            legendItem("Stuck / long hold", color: .red.opacity(0.4))
            legendItem("Untestable", color: .gray.opacity(0.2))
        }
        .font(.caption)
        .foregroundColor(.secondary)
    }

    private func legendItem(_ title: String, color: Color) -> some View {
        HStack(spacing: Spacing.xs) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 12, height: 12)
            Text(title)
        }
    }

    private var diagnosticsCard: some View {
        InspectorCard(title: "Live Diagnostics", systemImage: "waveform.path.ecg", status: nil) {
            EvidenceRow(label: "Held now", value: list(capture.heldKeys, empty: "None"))
            EvidenceRow(label: "Chatter (two presses within 40 ms)", value: list(capture.chatterKeys, empty: "None detected"))
            EvidenceRow(label: "Stuck or held over 2 s", value: list(capture.stuckKeys, empty: "None detected"))
            EvidenceRow(label: "Auto-repeat events", value: "\(capture.totalAutoRepeats)")
            if !capture.chatterKeys.isEmpty {
                InteractiveNotice(message: "Chatter means one physical press produced two key presses. Retest those keys slowly; repeated chatter indicates a failing key switch.")
            }
            if !capture.stuckKeys.isEmpty {
                InteractiveNotice(message: "A key stayed down for more than 2 seconds. If you were not holding it, the key is sticking or the switch is shorted.", tint: .red)
            }
        }
    }

    private func list(_ codes: [UInt16], empty: String) -> String {
        codes.isEmpty ? empty : codes.map(name).joined(separator: ", ")
    }

    private var manualChecksCard: some View {
        InspectorCard(title: hasTouchBar ? "Touch Bar & System Keys" : "System-Handled Keys", systemImage: "hand.tap", status: nil) {
            Text("macOS handles these keys before apps see them, so confirm each one by watching the system respond.")
                .font(.callout)
                .foregroundColor(.secondary)
            ForEach(manualItems, id: \.self) { item in
                Toggle(item, isOn: manualItemBinding(item))
                    .toggleStyle(.checkbox)
            }
        }
    }

    private func manualItemBinding(_ item: String) -> Binding<Bool> {
        Binding(get: { confirmedManualItems[item] ?? false }, set: { confirmedManualItems[item] = $0 })
    }

    private var backlightCard: some View {
        InspectorCard(title: ManualTestID.keyboardBacklight.title, systemImage: "light.max", status: nil) {
            if store.modelSpec?.hasKeyboardBacklight == false {
                InteractiveNotice(message: "The model catalog lists no keyboard backlight for this Mac; record your observation anyway.", systemImage: "info.circle", tint: .secondary)
            }
            InteractiveStepList(steps: [
                "Dim the room or shade the keyboard so the backlight turns on.",
                "Raise and lower the backlight with F5/F6 (Intel), the Touch Bar Control Strip, or Control Center › Keyboard Brightness.",
                "Every key legend should glow evenly; look for dark keys or uneven zones."
            ])
            ManualVerdictBar(test: .keyboardBacklight)
        }
    }
}

private enum FunctionRowChoice: String, CaseIterable, Identifiable {
    case automatic, physical, touchBar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: "Auto (from model)"
        case .physical: "Physical keys"
        case .touchBar: "Touch Bar"
        }
    }
}

private struct KeyCapView: View {
    let label: String
    let activity: KeyActivity?
    let isUntestable: Bool
    let isLastPressed: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        ZStack(alignment: .topTrailing) {
            shape.fill(fill)
            shape.strokeBorder(border, style: StrokeStyle(lineWidth: isLastPressed || isFlagged ? 2 : 1, dash: isUntestable ? [3, 2] : []))
            Text(label)
                .font(.system(size: label.count > 2 ? 9 : 12, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 2)
                .foregroundColor(activity?.isDown == true ? .white : .primary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let count = activity?.pressCount, count > 0 {
                Text("\(count)")
                    .font(.system(size: 8, weight: .bold).monospacedDigit())
                    .foregroundColor(.secondary)
                    .padding(3)
            }
        }
    }

    private var isFlagged: Bool { activity?.stuckDetected == true || (activity?.chatterCount ?? 0) > 0 }

    private var fill: Color {
        guard let activity else { return isUntestable ? Color.gray.opacity(0.2) : Color.primary.opacity(0.07) }
        if activity.isDown { return .accentColor }
        if activity.stuckDetected { return Color.red.opacity(0.4) }
        if activity.chatterCount > 0 { return Color.orange.opacity(0.4) }
        if activity.pressCount > 0 { return Color.green.opacity(0.3) }
        return isUntestable ? Color.gray.opacity(0.2) : Color.primary.opacity(0.07)
    }

    private var border: Color {
        if activity?.stuckDetected == true { return .red }
        if (activity?.chatterCount ?? 0) > 0 { return .orange }
        if isLastPressed { return .accentColor }
        return Color.primary.opacity(0.15)
    }
}
