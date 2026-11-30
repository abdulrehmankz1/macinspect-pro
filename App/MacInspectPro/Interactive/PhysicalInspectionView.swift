import SwiftUI
import MacInspectKit

/// Hands-on checks of the case, hinge, keyboard deck and charger; the inspector judges each by eye.
struct PhysicalInspectionView: View {
    @EnvironmentObject private var store: InspectionStore
    @State private var revealsSerial = false
    @State private var caseSerial = ""
    @State private var serialsMatch: Bool?

    init() {}

    private static let matchLabel = "Case serial matches software serial"

    var body: some View {
        InteractiveTestPage(
            title: "Physical Inspection",
            systemImage: "magnifyingglass",
            subtitle: "Software cannot see repairs, liquid damage or wear. Check each item by eye and by hand, then record what you find."
        ) {
            serialCard
            screwsCard
            liquidCard
            hingeCard
            chassisCard
            wearCard
            chargerCard
        }
        .onAppear { restoreComparison() }
        .onDisappear {
            revealsSerial = false
            caseSerial = ""
        }
    }

    // MARK: Serial

    private var softwareSerial: String? {
        guard let serial = store.snapshot?.hardware.serialNumber, !serial.isEmpty else { return nil }
        return serial
    }

    private var serialEvidence: [Evidence] {
        guard let serialsMatch else { return [] }
        return [Evidence(Self.matchLabel, serialsMatch ? "Yes" : "No")]
    }

    private var serialCard: some View {
        InspectorCard(title: ManualTestID.chassisSerialMatch.title, systemImage: "barcode.viewfinder", status: nil) {
            InteractiveStepList(steps: [
                "Close the lid and turn the MacBook over on a soft surface.",
                "Read the serial printed in small text near the hinge on the bottom case.",
                "If the seller has the original box or receipt, check that its serial matches too.",
                "Type the case serial below and compare it with the serial macOS reports."
            ])
            if let softwareSerial {
                serialComparison(softwareSerial)
                ManualVerdictBar(
                    test: .chassisSerialMatch,
                    evidence: serialEvidence,
                    passEnabled: serialsMatch == true,
                    passRequirement: "Pass becomes available once the case serial is compared and matches."
                )
            } else {
                InteractiveNotice(
                    message: "macOS did not report a serial number, so there is nothing to compare against. Run detection again or skip this check.",
                    systemImage: "questionmark.circle",
                    tint: .secondary
                )
                ManualVerdictBar(
                    test: .chassisSerialMatch,
                    passRequirement: "Only Skip is available without a software serial.",
                    skipOnly: true
                )
            }
        }
    }

    @ViewBuilder
    private func serialComparison(_ serial: String) -> some View {
        HStack(spacing: Spacing.md) {
            EvidenceRow(label: "Serial reported by macOS", value: revealsSerial ? serial : Redaction.apply(serial, privacy: store.serialPrivacy))
            Toggle("Reveal for comparison", isOn: $revealsSerial)
                .toggleStyle(.switch)
                .controlSize(.small)
                .fixedSize()
        }
        HStack(spacing: Spacing.sm) {
            TextField("Serial printed on the bottom case", text: $caseSerial)
                .textFieldStyle(.roundedBorder)
                .disableAutocorrection(true)
                .onSubmit { compare(with: serial) }
            Button("Compare") { compare(with: serial) }
                .disabled(Self.normalized(caseSerial).isEmpty)
        }
        .onChange(of: caseSerial) { _ in serialsMatch = nil }
        if let serialsMatch {
            if serialsMatch {
                InteractiveNotice(message: "The case serial matches the serial macOS reports.", systemImage: "checkmark.circle.fill", tint: .green)
            } else {
                InteractiveNotice(message: "The serials do not match. A mismatch can mean the bottom case or logic board was replaced; recording Fail is suggested.")
            }
        }
    }

    private func compare(with serial: String) {
        let typed = Self.normalized(caseSerial)
        guard !typed.isEmpty else { return }
        serialsMatch = typed == Self.normalized(serial)
    }

    private static func normalized(_ value: String) -> String {
        value.filter { !$0.isWhitespace }.uppercased()
    }

    private func restoreComparison() {
        guard serialsMatch == nil,
              let value = store.result(for: .chassisSerialMatch)?.evidence.first(where: { $0.label == Self.matchLabel })?.value
        else { return }
        serialsMatch = value == "Yes"
    }

    // MARK: Checklist

    private var screwsCard: some View {
        checkCard(.physicalScrews, systemImage: "screwdriver", lookFor: [
            "All bottom case screws are present and the same type.",
            "Screw heads are not stripped, scratched or chewed around the slot.",
            "No mismatched or non-Apple screws and no gaps where the case is lifted.",
            "Damaged or missing screws mean the Mac has been opened; ask the seller why."
        ])
    }

    private var liquidCard: some View {
        checkCard(.physicalLiquidDamage, systemImage: "drop.triangle", lookFor: [
            "Sticky, crunchy or unresponsive keys.",
            "Green or white corrosion inside or around the ports.",
            "Stains or tide marks under the keycaps and around the keyboard deck.",
            "A sweet, sour or burnt smell from the vents or keyboard."
        ])
    }

    private var hingeCard: some View {
        checkCard(.physicalHinge, systemImage: "laptopcomputer", lookFor: [
            "The screen holds any angle without sagging or bouncing back.",
            "Opening and closing is smooth with no creaking or grinding.",
            "The display does not wobble when you tap the top edge."
        ]) {
            if !flexIssues.isEmpty {
                ForEach(flexIssues, id: \.self) { issue in
                    InteractiveNotice(message: "Known for this model: \(issue)", systemImage: "info.circle", tint: .orange)
                }
                Text("Open the lid slowly past 40° with a white screen and watch the bottom edge for uneven light or flicker.")
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var flexIssues: [String] {
        (store.modelSpec?.knownIssues ?? []).filter { $0.localizedCaseInsensitiveContains("flex") }
    }

    private var chassisCard: some View {
        checkCard(.physicalChassis, systemImage: "cube", lookFor: [
            "Dents or cracks on all four corners, especially near the hinge.",
            "A lid that is bent, twisted or does not close flush.",
            "The Mac sits flat on a table without rocking; rocking points to a bent case.",
            "Gaps between the lid and the base that differ from side to side."
        ])
    }

    private var wearCard: some View {
        checkCard(.physicalKeyboardWear, systemImage: "keyboard", lookFor: [
            "Shiny or polished keycaps, worn legends or missing coating.",
            "Palm rest discoloration, worn finish or marks where wrists rest.",
            "Heavy wear alongside a low battery cycle count can mean the battery was replaced or the history is not what it seems."
        ], evidence: wearEvidence) {
            if let cycles = store.snapshot?.battery.cycleCount {
                EvidenceRow(label: "Battery cycle count", value: "\(cycles)")
            }
        }
    }

    private var wearEvidence: [Evidence] {
        guard let cycles = store.snapshot?.battery.cycleCount else { return [] }
        return [Evidence("Battery cycle count", "\(cycles)")]
    }

    private var chargerCard: some View {
        checkCard(.physicalCharger, systemImage: "powerplug", lookFor: chargerLookFor, evidence: chargerEvidence) {
            if chargerEvidence.isEmpty {
                Text("No power adapter was reported. Connect the charger and run detection again to compare its wattage.")
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(chargerEvidence.enumerated()), id: \.offset) { _, item in
                    EvidenceRow(label: item.label, value: item.value)
                }
            }
        }
    }

    private var chargerLookFor: [String] {
        var items = [
            "A genuine Apple adapter: Apple logo, clean printing, consistent weight and fit.",
            "The wattage printed on the adapter matches what macOS reports below.",
            "No fraying, kinks, exposed wire or melted spots along the cable."
        ]
        if store.modelSpec?.ports.magSafe != false {
            items.append("The MagSafe connector snaps on firmly, sits flat and its pins are clean and straight.")
        }
        return items
    }

    private var chargerEvidence: [Evidence] {
        var items: [Evidence] = []
        if let watts = store.snapshot?.battery.adapterWatts {
            items.append(Evidence("Adapter wattage reported by macOS", "\(watts) W"))
        }
        if let name = store.snapshot?.battery.adapterName, !name.isEmpty {
            items.append(Evidence("Adapter reported by macOS", name))
        }
        return items
    }

    // MARK: Building blocks

    private func checkCard(_ test: ManualTestID, systemImage: String, lookFor: [String], evidence: [Evidence] = []) -> some View {
        checkCard(test, systemImage: systemImage, lookFor: lookFor, evidence: evidence) { EmptyView() }
    }

    private func checkCard<Extra: View>(
        _ test: ManualTestID,
        systemImage: String,
        lookFor: [String],
        evidence: [Evidence] = [],
        @ViewBuilder extra: () -> Extra
    ) -> some View {
        InspectorCard(title: test.title, systemImage: systemImage, status: nil) {
            Text("What to look for")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
            PhysicalBulletList(items: lookFor)
            extra()
            ManualVerdictBar(test: test, evidence: evidence)
        }
    }
}

/// Unordered checklist of things to look for.
private struct PhysicalBulletList: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ForEach(items, id: \.self) { item in
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text("•").foregroundColor(.secondary)
                    Text(item)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
