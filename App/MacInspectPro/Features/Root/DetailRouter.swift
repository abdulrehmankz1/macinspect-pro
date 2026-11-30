import SwiftUI

/// Maps the sidebar selection to its screen.
struct DetailRouter: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        Group {
            switch store.selection ?? .dashboard {
            case .guided: GuidedInspectionView()
            case .dashboard: DashboardView()
            case .hardware: HardwareView()
            case .battery: BatteryView()
            case .storage: SSDHealthView()
            case .display: DisplayView()
            case .keyboardTrackpad: KeyboardTrackpadView()
            case .audioCamera: AudioCameraView()
            case .ports: PortsView()
            case .performance: PerformanceView()
            case .security: SecurityView()
            case .report: InspectionReportView()
            case .settings: SettingsView()
            }
        }
        .frame(minWidth: 760, maxWidth: .infinity, maxHeight: .infinity)
    }
}
