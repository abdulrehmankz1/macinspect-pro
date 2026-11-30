import SwiftUI
import MacInspectKit

struct HardwareView: View {
    @EnvironmentObject private var store: InspectionStore
    @State private var pane: Pane = .overview

    enum Pane: String, CaseIterable, Identifiable, ScreenPane {
        case overview, physical
        var id: String { rawValue }
        var title: String { self == .overview ? "Overview" : "Physical Inspection" }
    }

    var body: some View {
        Group {
            switch pane {
            case .overview: overview
            case .physical: PhysicalInspectionView()
            }
        }
        .animation(.easeInOut(duration: 0.2), value: pane)
        .panePicker($pane)
        .navigationTitle("Hardware")
    }

    private var overview: some View {
        ScreenScaffold(title: "Hardware", subtitle: "Model, chip, memory and storage compared against the configurations Apple shipped, then a hands-on check of the case.") {
            if let snapshot = store.snapshot {
                SpecComparisonCard(hardware: snapshot.hardware, spec: store.modelSpec)
            }
            ResultListView(area: .hardware, sources: [.automatic], title: "Automatic Hardware Checks")
            ManualTestStatusCard(areas: [.hardware], title: "Physical Inspection", actionTitle: "Open Physical Inspection") { pane = .physical }
        }
    }
}
