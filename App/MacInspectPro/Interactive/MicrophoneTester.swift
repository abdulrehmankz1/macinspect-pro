import AVFoundation
import Foundation

/// In-memory mono sample store written by the input tap thread; every access is lock-protected.
final class MicrophoneSampleStore: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [Float] = []
    private var capacity = 0
    private var peak: Float = 0
    private var lastRMS: Float = 0

    func reset(capacity newCapacity: Int) {
        lock.lock()
        defer { lock.unlock() }
        samples.removeAll(keepingCapacity: false)
        samples.reserveCapacity(newCapacity)
        capacity = newCapacity
        peak = 0
        lastRMS = 0
    }

    func append(_ pointer: UnsafePointer<Float>, count: Int) {
        guard count > 0 else { return }
        let buffer = UnsafeBufferPointer(start: pointer, count: count)
        var sumOfSquares: Float = 0
        var bufferPeak: Float = 0
        for sample in buffer {
            sumOfSquares += sample * sample
            bufferPeak = max(bufferPeak, abs(sample))
        }
        lock.lock()
        defer { lock.unlock() }
        lastRMS = (sumOfSquares / Float(count)).squareRoot()
        peak = max(peak, bufferPeak)
        let room = capacity - samples.count
        if room > 0 { samples.append(contentsOf: buffer.prefix(room)) }
    }

    var levels: (rms: Float, peak: Float, sampleCount: Int, isFull: Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (lastRMS, peak, samples.count, samples.count >= capacity)
    }

    func takeSamples() -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        return samples
    }
}

/// Installs the input tap outside any actor so the audio-thread callback is never actor-isolated.
private enum MicrophoneTapInstaller {
    static func install(on input: AVAudioInputNode, format: AVAudioFormat, store: MicrophoneSampleStore) {
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { @Sendable (buffer, _) in
            guard let channel = buffer.floatChannelData?[0] else { return }
            store.append(channel, count: Int(buffer.frameLength))
        }
    }
}

/// Records up to 5 s from the default input into memory and plays it back. Nothing touches disk.
@MainActor
final class MicrophoneTester: ObservableObject {
    enum Phase: Equatable { case idle, recording, recorded, playing }

    static let maxDuration: Double = 5
    static let floorDBFS: Double = -80

    @Published private(set) var authorization: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .audio)
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var levelDBFS: Double = -80
    @Published private(set) var peakDBFS: Double?
    @Published private(set) var recordedSeconds: Double = 0
    @Published private(set) var hasPlayedBack = false
    @Published private(set) var inputDeviceName: String?
    @Published private(set) var errorMessage: String?

    private let store = MicrophoneSampleStore()
    private var recordEngine: AVAudioEngine?
    private var playbackEngine: AVAudioEngine?
    private var recordedSamples: [Float] = []
    private var sampleRate: Double = 48_000
    private var meterTask: Task<Void, Never>?
    private var playbackTask: Task<Void, Never>?

    var hasRecording: Bool { !recordedSamples.isEmpty }

    func refreshAuthorization() {
        authorization = AVCaptureDevice.authorizationStatus(for: .audio)
        inputDeviceName = AudioDeviceInspector.defaultInputName()
    }

    func requestAccess() async {
        _ = await AVCaptureDevice.requestAccess(for: .audio)
        refreshAuthorization()
    }

    func startRecording() {
        guard authorization == .authorized, phase != .recording else { return }
        stopPlayback()
        errorMessage = nil
        inputDeviceName = AudioDeviceInspector.defaultInputName()
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            errorMessage = "No microphone input is available."
            return
        }
        sampleRate = format.sampleRate
        store.reset(capacity: Int(format.sampleRate * Self.maxDuration))
        MicrophoneTapInstaller.install(on: input, format: format, store: store)
        do {
            engine.prepare()
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            errorMessage = "Could not start the microphone: \(error.localizedDescription)"
            return
        }
        recordEngine = engine
        recordedSamples = []
        peakDBFS = nil
        hasPlayedBack = false
        phase = .recording
        meterTask?.cancel()
        meterTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.phase == .recording else { return }
                let levels = self.store.levels
                self.levelDBFS = Self.dbfs(levels.rms)
                self.recordedSeconds = Double(levels.sampleCount) / self.sampleRate
                if levels.isFull {
                    self.stopRecording()
                    return
                }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }
    }

    func stopRecording() {
        guard phase == .recording, let engine = recordEngine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        recordEngine = nil
        meterTask?.cancel()
        meterTask = nil
        let levels = store.levels
        recordedSamples = store.takeSamples()
        recordedSeconds = Double(recordedSamples.count) / sampleRate
        peakDBFS = recordedSamples.isEmpty ? nil : Self.dbfs(levels.peak)
        levelDBFS = Self.floorDBFS
        phase = recordedSamples.isEmpty ? .idle : .recorded
        if recordedSamples.isEmpty { errorMessage = "No audio was captured. Check the input device in System Settings › Sound." }
    }

    func play() {
        guard hasRecording, phase != .recording else { return }
        stopPlayback()
        let frameCount = AVAudioFrameCount(recordedSamples.count)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let destination = buffer.floatChannelData?[0] else {
            errorMessage = "Playback format is not supported."
            return
        }
        buffer.frameLength = frameCount
        recordedSamples.withUnsafeBufferPointer { source in
            if let base = source.baseAddress { destination.update(from: base, count: source.count) }
        }
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        do {
            engine.prepare()
            try engine.start()
        } catch {
            errorMessage = "Could not start playback: \(error.localizedDescription)"
            return
        }
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        player.play()
        playbackEngine = engine
        phase = .playing
        hasPlayedBack = true
        let duration = Double(frameCount) / sampleRate
        playbackTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64((duration + 0.3) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.stopPlayback()
        }
    }

    func stopPlayback() {
        playbackTask?.cancel()
        playbackTask = nil
        playbackEngine?.stop()
        playbackEngine = nil
        if phase == .playing { phase = .recorded }
    }

    /// Stops everything and discards the in-memory recording.
    func shutdown() {
        if phase == .recording { stopRecording() }
        stopPlayback()
        recordedSamples = []
        store.reset(capacity: 0)
        phase = .idle
    }

    static func dbfs(_ amplitude: Float) -> Double {
        guard amplitude > 0 else { return floorDBFS }
        return max(floorDBFS, 20 * log10(Double(amplitude)))
    }
}
