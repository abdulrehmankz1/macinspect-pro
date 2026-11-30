import SwiftUI
import MacInspectKit

struct AudioCameraView: View {
    @EnvironmentObject private var store: InspectionStore
    @State private var pane: Pane = .devices

    enum Pane: String, CaseIterable, Identifiable, ScreenPane {
        case devices, audio, camera
        var id: String { rawValue }
        var title: String {
            switch self {
            case .devices: "Devices"
            case .audio: "Audio Tests"
            case .camera: "Camera Test"
            }
        }
    }

    var body: some View {
        Group {
            switch pane {
            case .devices: devices
            case .audio: AudioTestsView()
            case .camera: CameraTestView()
            }
        }
        .animation(.easeInOut(duration: 0.2), value: pane)
        .panePicker($pane)
        .navigationTitle("Audio & Camera")
    }

    private var devices: some View {
        ScreenScaffold(title: "Audio & Camera", subtitle: "Detected devices, then listen, record and look for yourself. Nothing is saved to disk or uploaded.") {
            if let av = store.snapshot?.audioVideo {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: Spacing.lg, alignment: .top)], spacing: Spacing.lg) {
                    deviceCard("Speakers & Outputs", systemImage: "speaker.wave.2", devices: av.outputDevices, builtIn: av.builtInSpeakersPresent, builtInLabel: "Built-in speakers")
                    deviceCard("Microphones & Inputs", systemImage: "mic", devices: av.inputDevices, builtIn: av.builtInMicrophonePresent, builtInLabel: "Built-in microphone")
                    deviceCard("Cameras", systemImage: "camera", devices: av.cameras, builtIn: nil, builtInLabel: "")
                }
            }
            ResultListView(areas: [.audio, .camera], sources: [.automatic], title: "Automatic Audio & Camera Checks")
            HStack(alignment: .top, spacing: Spacing.lg) {
                ManualTestStatusCard(areas: [.audio], title: "Audio Tests", actionTitle: "Open Audio Tests") { pane = .audio }
                ManualTestStatusCard(areas: [.camera], title: "Camera Test", actionTitle: "Open Camera Test") { pane = .camera }
            }
        }
    }

    private func deviceCard(_ title: String, systemImage: String, devices: [String], builtIn: Bool?, builtInLabel: String) -> some View {
        InspectorCard(title: title, systemImage: systemImage) {
            if let builtIn {
                EvidenceRow(label: builtInLabel, value: Format.flag(builtIn, yes: "Detected", no: "Not detected"))
            }
            if devices.isEmpty {
                Text("None reported").font(.callout).foregroundColor(.secondary)
            } else {
                ForEach(devices, id: \.self) { device in
                    HStack(spacing: Spacing.sm) {
                        Circle().fill(Color.secondary.opacity(0.5)).frame(width: 5, height: 5)
                        Text(device).font(.callout)
                    }
                }
            }
        }
    }
}
