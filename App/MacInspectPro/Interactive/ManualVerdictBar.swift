import SwiftUI
import MacInspectKit

/// Pass / Warning / Fail / Skip verdict for a manual test; the inspector always decides, the app only attaches evidence.
struct ManualVerdictBar: View {
    @EnvironmentObject private var store: InspectionStore
    private let test: ManualTestID
    private let evidence: [Evidence]
    private let passEnabled: Bool
    private let passRequirement: String?
    private let skipOnly: Bool
    @State private var notes = ""
    @State private var showsEvidence = false

    init(test: ManualTestID, evidence: [Evidence] = [], passEnabled: Bool = true, passRequirement: String? = nil, skipOnly: Bool = false) {
        self.test = test
        self.evidence = evidence
        self.passEnabled = passEnabled && !skipOnly
        self.passRequirement = passRequirement
        self.skipOnly = skipOnly
    }

    private static let notesLabel = "Inspector notes"

    private var applies: Bool { test.applies(to: store.modelSpec) }
    private var recorded: CheckResult? { store.result(for: test) }
    private var currentStatus: TestStatus { applies ? (recorded?.status ?? .notTested) : .notSupported }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.sm) {
                Text(test.title).font(.subheadline.weight(.semibold))
                Spacer(minLength: Spacing.sm)
                if let recorded, applies, recorded.source == .manual {
                    Text(InteractiveTime.clock(recorded.timestamp))
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                StatusBadge(status: currentStatus)
            }
            if applies {
                controls
            } else {
                Label(notSupportedReason, systemImage: "minus.circle")
                    .font(.callout)
                    .foregroundColor(.secondary)
            }
        }
        .padding(Spacing.md)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        .onAppear {
            syncNotes()
            recordNotSupportedIfNeeded()
        }
    }

    @ViewBuilder private var controls: some View {
        HStack(spacing: Spacing.sm) {
            verdictButton(.pass, title: "Pass").disabled(!passEnabled)
            verdictButton(.warning, title: "Warning").disabled(skipOnly)
            verdictButton(.fail, title: "Fail").disabled(skipOnly)
            verdictButton(.notTested, title: "Skip")
        }
        if !passEnabled {
            Label(passRequirement ?? "Pass becomes available once the required evidence is captured.", systemImage: "lock.fill")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        TextField("Notes (optional, saved with your verdict)", text: $notes)
            .textFieldStyle(.roundedBorder)
            .font(.callout)
        if evidenceChangedSinceVerdict {
            Label("New evidence was captured after your verdict. Record it again to attach the latest evidence.", systemImage: "arrow.triangle.2.circlepath")
                .font(.caption)
                .foregroundColor(.orange)
        }
        if !evidence.isEmpty {
            DisclosureGroup(isExpanded: $showsEvidence) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    ForEach(Array(evidence.enumerated()), id: \.offset) { _, item in
                        EvidenceRow(label: item.label, value: item.value)
                    }
                }
                .padding(.top, Spacing.xs)
            } label: {
                Text("Evidence attached to your verdict (\(evidence.count))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        if store.isDemoMode || recorded?.isSimulated == true {
            Text("Recorded in Demo Mode: this result is labeled SIMULATED.")
                .font(.caption)
                .foregroundColor(.purple)
        }
    }

    private func verdictButton(_ status: TestStatus, title: String) -> some View {
        let isSelected = recorded?.source == .manual && recorded?.status == status
        return Button {
            record(status)
        } label: {
            Label(title, systemImage: status.symbol)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(VerdictButtonStyle(tint: status.tint, isSelected: isSelected))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(status == .notTested ? "Skip for now; recorded as NOT TESTED." : "Record \(status.label)")
    }

    private var evidenceChangedSinceVerdict: Bool {
        guard let recorded, recorded.source == .manual, recorded.status.isCompleted else { return false }
        let previous = recorded.evidence.filter { $0.label != Self.notesLabel }
        return previous != evidence
    }

    private func record(_ status: TestStatus) {
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        store.recordManual(test, status: status, notes: trimmed.isEmpty ? nil : trimmed, evidence: evidence)
    }

    private func syncNotes() {
        guard notes.isEmpty, let saved = recorded?.evidence.first(where: { $0.label == Self.notesLabel }) else { return }
        notes = saved.value
    }

    private func recordNotSupportedIfNeeded() {
        guard !applies, recorded?.status != .notSupported else { return }
        store.recordManual(test, status: .notSupported, evidence: [Evidence("Reason", notSupportedReason)])
    }

    private var notSupportedReason: String {
        switch test {
        case .portHDMI: "This model has no HDMI port."
        case .portSDCard: "This model has no SD card reader."
        case .portMagSafe: "This model has no MagSafe port; it charges over USB-C."
        case .trackpadForceTouch: "This model's trackpad has no Force Touch."
        default: "Not available on this model."
        }
    }
}

private struct VerdictButtonStyle: ButtonStyle {
    let tint: Color
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        VerdictButtonBody(configuration: configuration, tint: tint, isSelected: isSelected)
    }
}

private struct VerdictButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color
    let isSelected: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .foregroundColor(isSelected ? .white : (isEnabled ? tint : .secondary))
            .padding(.vertical, Spacing.sm - 2)
            .padding(.horizontal, Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .fill(isSelected ? tint : tint.opacity(configuration.isPressed ? 0.22 : 0.1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                    .strokeBorder(isSelected ? Color.clear : tint.opacity(isEnabled ? 0.35 : 0.12))
            )
            .opacity(isEnabled ? 1 : 0.55)
            .contentShape(Rectangle())
    }
}
