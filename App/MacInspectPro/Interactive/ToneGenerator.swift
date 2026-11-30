import AVFoundation
import Foundation

enum ToneSignal: String, CaseIterable, Identifiable, Sendable {
    case sine440, sine1k, pinkNoise, sweep

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sine440: "440 Hz tone"
        case .sine1k: "1 kHz tone"
        case .pinkNoise: "Pink noise"
        case .sweep: "Sweep 20 Hz–20 kHz"
        }
    }
}

enum ToneChannel: String, CaseIterable, Identifiable, Sendable {
    case left, both, right

    var id: String { rawValue }

    var title: String {
        switch self {
        case .left: "Left"
        case .both: "Both"
        case .right: "Right"
        }
    }
}

/// Synthesis parameters shared with the real-time render thread; every access is lock-protected.
final class ToneRenderState: @unchecked Sendable {
    static let sweepDuration: Double = 30
    private static let fadeSeconds: Double = 0.08
    private static let maxAmplitude: Float = 0.25

    private let lock = NSLock()
    private var signal: ToneSignal = .sine440
    private var channel: ToneChannel = .both
    private var volume: Float = 0.4
    private var targetGain: Float = 0
    private var gain: Float = 0
    private var phase: Double = 0
    private var sweepElapsed: Double = 0
    private var sweepFinished = false
    private var pink: (Float, Float, Float) = (0, 0, 0)
    private var noiseSeed: UInt32 = 0x9E37_79B9

    func configure(signal newSignal: ToneSignal, channel newChannel: ToneChannel, volume newVolume: Double) {
        lock.lock()
        defer { lock.unlock() }
        if newSignal != signal {
            phase = 0
            sweepElapsed = 0
            sweepFinished = false
        }
        signal = newSignal
        channel = newChannel
        volume = Float(min(max(newVolume, 0), 1))
    }

    func setPlaying(_ playing: Bool) {
        lock.lock()
        defer { lock.unlock() }
        targetGain = playing ? 1 : 0
        if playing, signal == .sweep, sweepFinished {
            sweepElapsed = 0
            sweepFinished = false
        }
    }

    /// Current sweep frequency and whether the sweep has reached 20 kHz.
    var sweepStatus: (frequency: Double, finished: Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (Self.sweepFrequency(at: sweepElapsed), sweepFinished)
    }

    func render(frames: Int, sampleRate: Double, left: UnsafeMutablePointer<Float>?, right: UnsafeMutablePointer<Float>?) {
        lock.lock()
        defer { lock.unlock() }
        let fadeStep = Float(1 / (Self.fadeSeconds * sampleRate))
        let leftGain: Float = channel == .right ? 0 : 1
        let rightGain: Float = channel == .left ? 0 : 1
        let amplitude = Self.maxAmplitude * volume
        for frame in 0..<frames {
            if gain < targetGain { gain = min(targetGain, gain + fadeStep) } else if gain > targetGain { gain = max(targetGain, gain - fadeStep) }
            let sample = nextSample(sampleRate: sampleRate) * amplitude * gain
            left?[frame] = sample * leftGain
            right?[frame] = sample * rightGain
        }
    }

    private func nextSample(sampleRate: Double) -> Float {
        switch signal {
        case .sine440: return sine(frequency: 440, sampleRate: sampleRate)
        case .sine1k: return sine(frequency: 1000, sampleRate: sampleRate)
        case .sweep:
            guard !sweepFinished else { return 0 }
            let value = sine(frequency: Self.sweepFrequency(at: sweepElapsed), sampleRate: sampleRate)
            sweepElapsed += 1 / sampleRate
            if sweepElapsed >= Self.sweepDuration {
                sweepFinished = true
                targetGain = 0
            }
            return value
        case .pinkNoise:
            noiseSeed ^= noiseSeed << 13
            noiseSeed ^= noiseSeed >> 17
            noiseSeed ^= noiseSeed << 5
            let white = Float(noiseSeed) / Float(UInt32.max) * 2 - 1
            pink.0 = 0.99765 * pink.0 + white * 0.0990460
            pink.1 = 0.96300 * pink.1 + white * 0.2965164
            pink.2 = 0.57000 * pink.2 + white * 1.0526913
            return (pink.0 + pink.1 + pink.2 + white * 0.1848) * 0.3
        }
    }

    private func sine(frequency: Double, sampleRate: Double) -> Float {
        let value = Float(sin(phase))
        phase += 2 * Double.pi * frequency / sampleRate
        if phase > 2 * Double.pi { phase -= 2 * Double.pi }
        return value
    }

    private static func sweepFrequency(at elapsed: Double) -> Double {
        20 * pow(1000, min(elapsed, sweepDuration) / sweepDuration)
    }
}

/// Builds the render node outside any actor so the real-time callback is never actor-isolated.
private enum ToneSourceFactory {
    static func makeNode(state: ToneRenderState, sampleRate: Double) -> AVAudioSourceNode {
        AVAudioSourceNode { @Sendable (_, _, frameCount, audioBufferList) -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let left = buffers.count > 0 ? buffers[0].mData?.assumingMemoryBound(to: Float.self) : nil
            let right = buffers.count > 1 ? buffers[1].mData?.assumingMemoryBound(to: Float.self) : nil
            state.render(frames: Int(frameCount), sampleRate: sampleRate, left: left, right: right)
            return noErr
        }
    }
}

/// Gentle test-tone player with fade in/out and left/right/both panning. Nothing is recorded.
@MainActor
final class ToneGenerator: ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var sweepFrequency: Double?
    @Published private(set) var errorMessage: String?
    @Published var signal: ToneSignal = .sine440 { didSet { pushConfiguration() } }
    @Published var channel: ToneChannel = .both { didSet { pushConfiguration() } }
    @Published var volume: Double = 0.4 { didSet { pushConfiguration() } }

    private let state = ToneRenderState()
    private var engine: AVAudioEngine?
    private var stopTask: Task<Void, Never>?
    private var statusTask: Task<Void, Never>?
    private var configurationObserver: NSObjectProtocol?

    func play() {
        stopTask?.cancel()
        errorMessage = nil
        pushConfiguration()
        if let current = engine, !current.isRunning { tearDown() }
        if engine == nil {
            do {
                engine = try makeEngine()
            } catch {
                errorMessage = "Could not start audio output: \(error.localizedDescription)"
                return
            }
        }
        state.setPlaying(true)
        isPlaying = true
        startStatusUpdates()
    }

    func stop() {
        guard isPlaying else { return }
        state.setPlaying(false)
        isPlaying = false
        stopTask?.cancel()
        stopTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            self?.tearDown()
        }
    }

    func shutdown() {
        state.setPlaying(false)
        isPlaying = false
        stopTask?.cancel()
        tearDown()
    }

    private func tearDown() {
        statusTask?.cancel()
        statusTask = nil
        sweepFrequency = nil
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
        configurationObserver = nil
        engine?.stop()
        engine = nil
    }

    /// Output device changed (e.g. headphones plugged in): rebuild the engine on the new device.
    private func handleConfigurationChange() {
        let wasPlaying = isPlaying
        tearDown()
        if wasPlaying {
            isPlaying = false
            play()
        }
    }

    private func pushConfiguration() {
        state.configure(signal: signal, channel: channel, volume: volume)
    }

    private func makeEngine() throws -> AVAudioEngine {
        let engine = AVAudioEngine()
        let hardwareRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let sampleRate = hardwareRate > 0 ? hardwareRate : 48_000
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            throw ToneError.unsupportedFormat
        }
        let source = ToneSourceFactory.makeNode(state: state, sampleRate: sampleRate)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.prepare()
        try engine.start()
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.handleConfigurationChange()
            }
        }
        return engine
    }

    private func startStatusUpdates() {
        statusTask?.cancel()
        statusTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let status = self.state.sweepStatus
                if self.signal == .sweep, self.isPlaying {
                    self.sweepFrequency = status.frequency
                    if status.finished { self.stop() }
                } else {
                    self.sweepFrequency = nil
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    private enum ToneError: LocalizedError {
        case unsupportedFormat
        var errorDescription: String? { "The output format is not supported." }
    }
}
