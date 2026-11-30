import SwiftUI
import MacInspectKit

struct BatteryView: View {
    @EnvironmentObject private var store: InspectionStore

    /// Apple rates MacBook batteries for 1000 full charge cycles.
    static let ratedCycles = 1000

    var body: some View {
        ScreenScaffold(title: "Battery", subtitle: "Health, charge cycles and charging behaviour read from the battery controller.") {
            if let battery = store.snapshot?.battery {
                if battery.isPresent {
                    HStack(alignment: .top, spacing: Spacing.lg) {
                        healthCard(battery)
                        cyclesCard(battery)
                    }
                    detailsCard(battery)
                } else {
                    InspectorCard(title: "No battery detected", systemImage: "battery.0", status: store.results["battery.health"]?.status ?? .unknown) {
                        Text("macOS did not report an internal battery. A MacBook without a detectable battery needs service before purchase.")
                            .font(.callout)
                            .foregroundColor(.secondary)
                    }
                }
            }
            ResultListView(area: .battery)
        }
    }

    private var tint: Color {
        let status = store.status(for: .battery)
        return status.isCompleted || status == .unknown ? status.tint : .accentColor
    }

    private func healthCard(_ battery: BatteryInfo) -> some View {
        let health = DeviceSummary.batteryHealth(battery)
        return InspectorCard(title: "Maximum Capacity", systemImage: "battery.75") {
            HStack(spacing: Spacing.xl) {
                ProgressRing(fraction: Double(health ?? 0) / 100, tint: tint, lineWidth: 12, accessibilityTitle: "Battery health") {
                    VStack(spacing: 0) {
                        Text(health.map { "\($0)%" } ?? "—")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("health")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .frame(width: 130, height: 130)
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    EvidenceRow(label: "Design capacity", value: battery.designCapacitymAh.map { "\($0) mAh" } ?? Format.unavailable)
                    EvidenceRow(label: "Full charge capacity", value: battery.maxCapacitymAh.map { "\($0) mAh" } ?? Format.unavailable)
                    EvidenceRow(label: "Condition", value: Format.text(battery.condition))
                    Text("Below 80% Apple considers the battery consumed; expect shorter runtime and budget for a replacement.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func cyclesCard(_ battery: BatteryInfo) -> some View {
        let cycles = battery.cycleCount
        return InspectorCard(title: "Charge Cycles", systemImage: "arrow.triangle.2.circlepath") {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Text(cycles.map { "\($0)" } ?? "—")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("of \(Self.ratedCycles) rated cycles")
                    .foregroundColor(.secondary)
            }
            MeterBar(
                fraction: Double(cycles ?? 0) / Double(Self.ratedCycles),
                tint: tint,
                accessibilityTitle: "Cycles used of rated maximum"
            )
            Text("One cycle is 100% of capacity used, possibly across several partial charges. High counts on a young Mac suggest heavy use.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func detailsCard(_ battery: BatteryInfo) -> some View {
        InspectorCard(title: "Charging", systemImage: "bolt.fill") {
            EvidenceRow(label: "Current charge", value: Format.percent(battery.currentChargePercent))
            EvidenceRow(label: "Charging", value: Format.flag(battery.isCharging))
            EvidenceRow(label: "Power adapter connected", value: Format.flag(battery.externalPowerConnected))
            EvidenceRow(label: "Fully charged", value: Format.flag(battery.fullyCharged))
            EvidenceRow(label: "Adapter", value: adapterDescription(battery))
            EvidenceRow(label: "Temperature", value: battery.temperatureCelsius.map { "\(Format.number($0)) °C" } ?? Format.unavailable)
            EvidenceRow(label: "Voltage", value: battery.voltageMillivolts.map { "\(Format.number(Double($0) / 1000, fractionDigits: 2)) V" } ?? Format.unavailable)
        }
    }

    private func adapterDescription(_ battery: BatteryInfo) -> String {
        switch (battery.adapterName, battery.adapterWatts) {
        case let (name?, watts?): "\(name) (\(watts) W)"
        case let (name?, nil): name
        case let (nil, watts?): "\(watts) W"
        case (nil, nil): Format.unavailable
        }
    }
}
