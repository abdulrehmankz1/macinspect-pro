import SwiftUI
import MacInspectKit

/// Groups manual tests by the interactive screen that performs them.
enum InteractiveSuite: String, CaseIterable, Identifiable, Hashable {
    case display, keyboard, trackpad, audio, camera, ports, physical

    var id: String { rawValue }

    init(test: ManualTestID) {
        switch test.area {
        case .display: self = .display
        case .keyboard: self = .keyboard
        case .trackpad: self = .trackpad
        case .camera: self = .camera
        case .audio: self = .audio
        case .hardware: self = .physical
        default: self = .ports
        }
    }

    var title: String {
        switch self {
        case .display: "Display Tests"
        case .keyboard: "Keyboard Test"
        case .trackpad: "Trackpad Test"
        case .audio: "Audio Tests"
        case .camera: "Camera Test"
        case .ports: "Ports & Connectivity Tests"
        case .physical: "Physical Inspection"
        }
    }

    var systemImage: String {
        switch self {
        case .display: InspectionArea.display.systemImage
        case .keyboard: InspectionArea.keyboard.systemImage
        case .trackpad: InspectionArea.trackpad.systemImage
        case .audio: InspectionArea.audio.systemImage
        case .camera: InspectionArea.camera.systemImage
        case .ports: InspectionArea.connectivity.systemImage
        case .physical: InspectionArea.hardware.systemImage
        }
    }
}

/// Embeds the interactive view that belongs to a suite.
struct InteractiveSuiteContent: View {
    let suite: InteractiveSuite

    var body: some View {
        switch suite {
        case .display: DisplayTestsView()
        case .keyboard: KeyboardTestView()
        case .trackpad: TrackpadTestView()
        case .audio: AudioTestsView()
        case .camera: CameraTestView()
        case .ports: PortsTestsView()
        case .physical: PhysicalInspectionView()
        }
    }
}

/// Sheet presenting one interactive suite; the embedded page supplies its own banner and scrolling.
struct InteractiveTestSheet: View {
    @Environment(\.dismiss) private var dismiss
    let suite: InteractiveSuite

    var body: some View {
        VStack(spacing: 0) {
            InteractiveSuiteContent(suite: suite)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Label(suite.title, systemImage: suite.systemImage)
                    .font(.callout)
                    .foregroundColor(.secondary)
                Spacer()
                Button("Done") { dismiss() }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.md)
        }
        .frame(minWidth: 900, idealWidth: 1000, minHeight: 640, idealHeight: 760)
    }
}
