import AppKit
import AVFoundation
import CoreMedia
import SwiftUI

/// Owns the capture session; configuration and start/stop run on a private serial queue, frames are only counted.
final class CameraCaptureSession: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    struct Configuration: Equatable, Sendable {
        let deviceName: String
        let width: Int32
        let height: Int32
    }

    enum SetupError: LocalizedError, Sendable {
        case noCamera, cannotAddInput, cannotAddOutput, failed(String)

        var errorDescription: String? {
            switch self {
            case .noCamera: "No built-in camera was found."
            case .cannotAddInput: "The camera could not be opened. Another app may be using it."
            case .cannotAddOutput: "The camera video output could not be configured."
            case .failed(let reason): reason
            }
        }
    }

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.macinspectpro.camera.session")
    private let frameQueue = DispatchQueue(label: "com.macinspectpro.camera.frames")
    private let output = AVCaptureVideoDataOutput()
    private let lock = NSLock()
    private var frames = 0
    /// Only touched on `sessionQueue`.
    private var configuration: Configuration?

    var frameCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return frames
    }

    func start(completion: @escaping @Sendable (Result<Configuration, SetupError>) -> Void) {
        sessionQueue.async { [self] in
            do {
                let configured = try configureIfNeeded()
                if !session.isRunning { session.startRunning() }
                completion(.success(configured))
            } catch let error as SetupError {
                completion(.failure(error))
            } catch {
                completion(.failure(.failed(error.localizedDescription)))
            }
        }
    }

    func stop() {
        sessionQueue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    private func configureIfNeeded() throws -> Configuration {
        if let configuration { return configuration }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified)
            ?? AVCaptureDevice.default(for: .video) else {
            throw SetupError.noCamera
        }
        let input = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .high
        guard session.canAddInput(input) else { throw SetupError.cannotAddInput }
        session.addInput(input)
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: frameQueue)
        guard session.canAddOutput(output) else { throw SetupError.cannotAddOutput }
        session.addOutput(output)
        let dimensions = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        let configured = Configuration(deviceName: device.localizedName, width: dimensions.width, height: dimensions.height)
        configuration = configured
        return configured
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        lock.lock()
        frames += 1
        lock.unlock()
    }
}

/// Main-actor state for the camera test UI.
@MainActor
final class CameraTestModel: ObservableObject {
    @Published private(set) var authorization: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published private(set) var configuration: CameraCaptureSession.Configuration?
    @Published private(set) var isRunning = false
    @Published private(set) var frameCount = 0
    @Published private(set) var errorMessage: String?

    let capture = CameraCaptureSession()
    private var pollTask: Task<Void, Never>?

    func refreshAuthorization() {
        authorization = AVCaptureDevice.authorizationStatus(for: .video)
    }

    func requestAccess() async {
        _ = await AVCaptureDevice.requestAccess(for: .video)
        refreshAuthorization()
        if authorization == .authorized { start() }
    }

    func start() {
        guard authorization == .authorized, !isRunning else { return }
        isRunning = true
        errorMessage = nil
        capture.start { result in
            Task { @MainActor in self.apply(result) }
        }
        pollTask?.cancel()
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self, !Task.isCancelled else { return }
                self.frameCount = self.capture.frameCount
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
        capture.stop()
        isRunning = false
    }

    private func apply(_ result: Result<CameraCaptureSession.Configuration, CameraCaptureSession.SetupError>) {
        switch result {
        case .success(let configuration):
            self.configuration = configuration
        case .failure(let error):
            errorMessage = error.localizedDescription
            stop()
        }
    }
}

/// Live preview backed by AVCaptureVideoPreviewLayer.
struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> CameraPreviewNSView {
        CameraPreviewNSView(session: session)
    }

    func updateNSView(_ nsView: CameraPreviewNSView, context: Context) {}
}

final class CameraPreviewNSView: NSView {
    private let previewLayer: AVCaptureVideoPreviewLayer

    init(session: AVCaptureSession) {
        previewLayer = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        let host = CALayer()
        host.backgroundColor = NSColor.black.cgColor
        layer = host
        wantsLayer = true
        previewLayer.videoGravity = .resizeAspect
        host.addSublayer(previewLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        super.layout()
        previewLayer.frame = bounds
    }
}
