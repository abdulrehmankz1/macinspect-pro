import AVFoundation
import SwiftUI
import MacInspectKit

/// Live FaceTime camera preview. Video is never recorded, stored or uploaded.
struct CameraTestView: View {
    @StateObject private var camera = CameraTestModel()

    init() {}

    var body: some View {
        InteractiveTestPage(
            title: "Camera Test",
            systemImage: "camera",
            subtitle: "Shows a live preview from the built-in FaceTime camera so you can judge focus, color and the lens. Frames are only counted, never recorded."
        ) {
            InspectorCard(title: "Live Preview", systemImage: "video", status: nil) {
                content
            }
            InspectorCard(title: ManualTestID.cameraPreview.title, systemImage: "checkmark.seal", status: nil) {
                InteractiveStepList(steps: [
                    "The green indicator light next to the camera must turn on while the preview runs.",
                    "Move a hand toward the camera: the image should stay reasonably sharp at arm's length.",
                    "Check colors against a white sheet of paper; there should be no strong tint.",
                    "Look for blurry spots, haze or dust that stays in place (lens or display-glass damage)."
                ])
                ManualVerdictBar(
                    test: .cameraPreview,
                    evidence: evidence,
                    passEnabled: camera.frameCount > 0,
                    passRequirement: "Pass unlocks once the camera delivers live frames."
                )
            }
        }
        .onAppear {
            camera.refreshAuthorization()
            camera.start()
        }
        .onDisappear { camera.stop() }
    }

    @ViewBuilder private var content: some View {
        switch camera.authorization {
        case .authorized:
            ZStack {
                CameraPreview(session: camera.capture.session)
                if camera.frameCount == 0, camera.errorMessage == nil {
                    ProgressView("Starting camera…").foregroundColor(.white)
                }
            }
            .frame(minHeight: 280, idealHeight: 360)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            if let error = camera.errorMessage {
                InteractiveNotice(message: error)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                EvidenceRow(label: "Camera", value: camera.configuration?.deviceName ?? "—")
                EvidenceRow(label: "Resolution", value: resolution ?? "—")
                EvidenceRow(label: "Frames received", value: "\(camera.frameCount)")
            }
            HStack {
                Text("Nothing is recorded; the preview stops when you leave this screen.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Button(camera.isRunning ? "Stop Preview" : "Start Preview") {
                    if camera.isRunning { camera.stop() } else { camera.start() }
                }
            }
        case .notDetermined:
            Text("MacInspect Pro needs camera access to show a live preview. Nothing is recorded or uploaded.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Button("Allow Camera Access") {
                Task { await camera.requestAccess() }
            }
            .buttonStyle(.borderedProminent)
        default:
            InteractiveNotice(message: "Camera access is denied. \(PrivacySettingsLink.camera.instructions)", systemImage: "video.slash")
            Text("Until access is granted this test remains NOT TESTED.")
                .font(.caption)
                .foregroundColor(.secondary)
            Button("Open Privacy Settings") { PrivacySettingsLink.camera.open() }
        }
    }

    private var resolution: String? {
        camera.configuration.map { "\($0.width)×\($0.height)" }
    }

    private var evidence: [Evidence] {
        guard let configuration = camera.configuration, camera.frameCount > 0 else { return [] }
        return [
            Evidence("Camera", configuration.deviceName),
            Evidence("Resolution", resolution ?? "Unknown"),
            Evidence("Frames received", frameMilestone),
            Evidence("Video recorded", "No (live preview only)")
        ]
    }

    /// Stable milestone so the evidence does not change with every frame.
    private var frameMilestone: String {
        let milestone = [1000, 300, 30, 1].first { camera.frameCount >= $0 } ?? 0
        return milestone >= 30 ? "\(milestone)+ live frames" : "\(camera.frameCount) live frames"
    }
}
