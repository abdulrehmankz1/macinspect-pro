import SwiftUI
import MacInspectKit

struct DisplayView: View {
    @EnvironmentObject private var store: InspectionStore
    @State private var pane: Pane = .overview

    enum Pane: String, CaseIterable, Identifiable, ScreenPane {
        case overview, tests
        var id: String { rawValue }
        var title: String { self == .overview ? "Overview" : "Interactive Tests" }
    }

    var body: some View {
        Group {
            switch pane {
            case .overview: overview
            case .tests: DisplayTestsView()
            }
        }
        .animation(.easeInOut(duration: 0.2), value: pane)
        .panePicker($pane)
        .navigationTitle("Display")
    }

    private var overview: some View {
        ScreenScaffold(title: "Display", subtitle: "Panel information from macOS, then full-screen tests you judge with your own eyes.") {
            if let displays = store.snapshot?.displays, !displays.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: Spacing.lg, alignment: .top)], spacing: Spacing.lg) {
                    ForEach(displays.indices, id: \.self) { index in
                        displayCard(displays[index])
                    }
                }
            }
            ResultListView(area: .display, sources: [.automatic], title: "Automatic Display Checks")
            ManualTestStatusCard(areas: [.display]) { pane = .tests }
        }
    }

    private func displayCard(_ display: DisplayInfo) -> some View {
        InspectorCard(title: display.name, systemImage: display.isBuiltIn ? "laptopcomputer" : "display") {
            EvidenceRow(label: "Type", value: display.isBuiltIn ? "Built-in" : "External")
            EvidenceRow(label: "Resolution", value: resolution(display))
            EvidenceRow(label: "Refresh rate", value: display.refreshRateHz.map { "\(Format.number($0, fractionDigits: 0)) Hz" } ?? Format.unavailable)
            EvidenceRow(label: "Extended dynamic range", value: Format.flag(display.supportsEDR, yes: "Supported", no: "Not supported"))
            EvidenceRow(label: "Panel", value: Format.text(display.displayType))
        }
    }

    private func resolution(_ display: DisplayInfo) -> String {
        guard let width = display.pixelWidth, let height = display.pixelHeight else { return Format.unavailable }
        return "\(width) × \(height)"
    }
}
