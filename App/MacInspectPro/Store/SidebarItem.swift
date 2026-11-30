import Foundation
import MacInspectKit

/// Top-level navigation destinations shown in the sidebar.
enum SidebarItem: String, CaseIterable, Identifiable, Hashable {
    case guided, dashboard, hardware, battery, storage, display, keyboardTrackpad, audioCamera, ports, performance, security, report, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .guided: "Guided Inspection"
        case .dashboard: "Dashboard"
        case .hardware: "Hardware"
        case .battery: "Battery"
        case .storage: "SSD Health"
        case .display: "Display"
        case .keyboardTrackpad: "Keyboard & Trackpad"
        case .audioCamera: "Audio & Camera"
        case .ports: "Ports & Connectivity"
        case .performance: "Performance"
        case .security: "Security"
        case .report: "Inspection Report"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .guided: "list.bullet.clipboard"
        case .dashboard: "gauge"
        case .hardware: InspectionArea.hardware.systemImage
        case .battery: InspectionArea.battery.systemImage
        case .storage: InspectionArea.storage.systemImage
        case .display: InspectionArea.display.systemImage
        case .keyboardTrackpad: InspectionArea.keyboard.systemImage
        case .audioCamera: InspectionArea.audio.systemImage
        case .ports: InspectionArea.connectivity.systemImage
        case .performance: InspectionArea.performance.systemImage
        case .security: InspectionArea.security.systemImage
        case .report: "doc.text.magnifyingglass"
        case .settings: "gearshape"
        }
    }

    /// Inspection areas whose results roll up into this section.
    var areas: [InspectionArea] {
        switch self {
        case .hardware: [.hardware]
        case .battery: [.battery]
        case .storage: [.storage]
        case .display: [.display]
        case .keyboardTrackpad: [.keyboard, .trackpad]
        case .audioCamera: [.audio, .camera]
        case .ports: [.connectivity]
        case .performance: [.performance, .thermal]
        case .security: [.security]
        case .guided, .dashboard, .report, .settings: []
        }
    }

    var isInspectionArea: Bool { !areas.isEmpty }

    static let inspectionSections: [SidebarItem] = allCases.filter(\.isInspectionArea)

    static func section(for area: InspectionArea) -> SidebarItem {
        inspectionSections.first { $0.areas.contains(area) } ?? .dashboard
    }
}
