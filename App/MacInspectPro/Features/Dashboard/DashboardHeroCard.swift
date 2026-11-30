import SwiftUI
import MacInspectKit

/// Headline card describing the detected Mac.
struct DashboardHeroCard: View {
    @EnvironmentObject private var store: InspectionStore
    let summary: DeviceSummary

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: Spacing.md, alignment: .topLeading)]

    var body: some View {
        InspectorCard {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                HStack(alignment: .top, spacing: Spacing.lg) {
                    Image(systemName: "laptopcomputer")
                        .font(.system(size: 34, weight: .light))
                        .foregroundColor(.accentColor)
                        .frame(width: 52, height: 52)
                        .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(summary.modelName)
                            .font(.system(size: 22, weight: .bold))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(identityLine)
                            .font(.callout)
                            .foregroundColor(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                Divider()
                LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.md) {
                    MetricTile(title: "Chip", value: Format.text(summary.chip), systemImage: "cpu")
                    MetricTile(title: "CPU", value: Format.text(summary.cpu), systemImage: "square.grid.3x3")
                    MetricTile(title: "GPU", value: Format.text(summary.gpu), systemImage: "cube.transparent")
                    MetricTile(title: "Memory", value: Format.text(summary.memory), systemImage: "memorychip")
                    MetricTile(title: "SSD", value: Format.text(summary.storage), systemImage: "internaldrive")
                    MetricTile(title: "Battery Health", value: Format.percent(summary.batteryHealthPercent), systemImage: "battery.75")
                    MetricTile(title: "Cycle Count", value: summary.cycleCount.map { "\($0)" } ?? Format.unavailable, systemImage: "arrow.triangle.2.circlepath")
                    MetricTile(title: "Serial", value: Redaction.apply(summary.serialNumber, privacy: store.serialPrivacy), systemImage: "barcode")
                }
            }
        }
    }

    private var identityLine: String {
        [summary.modelIdentifier, summary.year.map { String($0) }, summary.osVersion]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}
