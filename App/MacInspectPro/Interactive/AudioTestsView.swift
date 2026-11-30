import AVFoundation
import SwiftUI
import MacInspectKit

/// Speaker, headphone and microphone checks with generated test tones and an in-memory recording.
struct AudioTestsView: View {
    @EnvironmentObject private var store: InspectionStore
    @StateObject private var tone = ToneGenerator()
    @StateObject private var mic = MicrophoneTester()
    @State private var outputDevice: AudioOutputDevice?
    @State private var leftSpeakerDevice: String?
    @State private var rightSpeakerDevice: String?
    @State private var headphoneDevice: String?
    @State private var anyToneDevice: String?
    @State private var headphonesConfirmedManually = false

    init() {}

    var body: some View {
        InteractiveTestPage(
            title: "Audio Tests",
            systemImage: "speaker.wave.2",
            subtitle: "Play gentle test tones through each speaker and the headphone jack, then record a short microphone sample. Audio stays in memory and is never saved or uploaded."
        ) {
            outputCard
            speakerCard
            headphoneCard
            microphoneCard
        }
        .task {
            while !Task.isCancelled {
                outputDevice = AudioDeviceInspector.defaultOutput()
                mic.refreshAuthorization()
                noteToneActivity()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        .onChange(of: tone.channel) { _ in noteToneActivity() }
        .onChange(of: tone.isPlaying) { _ in noteToneActivity() }
        .onDisappear {
            tone.shutdown()
            mic.shutdown()
        }
    }

    // MARK: Output

    private var outputCard: some View {
        InspectorCard(title: "Tone Generator", systemImage: "waveform", status: nil) {
            HStack(spacing: Spacing.md) {
                Image(systemName: outputDevice?.isHeadphones == true ? "headphones" : "hifispeaker")
                    .foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(outputDevice?.name ?? "No output device found").font(.callout.weight(.semibold))
                    Text(outputDevice.map { "Default output · \($0.transport)\($0.isHeadphones ? " · headphones" : "")" } ?? "Check System Settings › Sound")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            HStack(spacing: Spacing.md) {
                Picker("Signal", selection: $tone.signal) {
                    ForEach(ToneSignal.allCases) { Text($0.title).tag($0) }
                }
                .frame(maxWidth: 280)
                Picker("Channel", selection: $tone.channel) {
                    ForEach(ToneChannel.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 240)
            }
            HStack(spacing: Spacing.md) {
                Image(systemName: "speaker.fill").foregroundColor(.secondary)
                Slider(value: $tone.volume, in: 0.05...1)
                    .frame(maxWidth: 220)
                Image(systemName: "speaker.wave.3.fill").foregroundColor(.secondary)
                Spacer()
                if let frequency = tone.sweepFrequency {
                    Text(frequency >= 1000 ? String(format: "%.1f kHz", frequency / 1000) : String(format: "%.0f Hz", frequency))
                        .font(.callout.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                Button {
                    if tone.isPlaying { tone.stop() } else { tone.play(); noteToneActivity() }
                } label: {
                    Label(tone.isPlaying ? "Stop" : "Play", systemImage: tone.isPlaying ? "stop.fill" : "play.fill")
                        .frame(minWidth: 70)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            if let error = tone.errorMessage {
                InteractiveNotice(message: error)
            }
            Text("Start with a low system volume. The tone fades in and out; the sweep rises slowly over \(Int(ToneRenderState.sweepDuration)) s and stops by itself.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private var speakerCard: some View {
        InspectorCard(title: "Built-in Speakers", systemImage: "hifispeaker.2", status: nil) {
            InteractiveStepList(steps: [
                "Unplug headphones so the built-in speakers are the output.",
                "Select Left and play: sound should come only from the left side. Repeat with Right.",
                "Use pink noise or the sweep at moderate volume to listen for rattles, buzzing or distortion."
            ])
            if outputDevice?.isHeadphones == true || outputDevice?.isBluetooth == true {
                InteractiveNotice(message: "The current output is not the built-in speakers. Disconnect headphones or Bluetooth audio first.")
            }
            ManualVerdictBar(
                test: .speakerLeft,
                evidence: speakerEvidence(channel: "Left", device: leftSpeakerDevice),
                passEnabled: leftSpeakerDevice != nil,
                passRequirement: "Pass unlocks after a left-only tone plays through the built-in speakers."
            )
            ManualVerdictBar(
                test: .speakerRight,
                evidence: speakerEvidence(channel: "Right", device: rightSpeakerDevice),
                passEnabled: rightSpeakerDevice != nil,
                passRequirement: "Pass unlocks after a right-only tone plays through the built-in speakers."
            )
        }
    }

    private var headphoneCard: some View {
        InspectorCard(title: "Headphone Jack", systemImage: "headphones", status: nil) {
            if store.modelSpec?.ports.headphoneJack == false {
                InteractiveNotice(message: "The model catalog lists no headphone jack for this Mac.", systemImage: "info.circle", tint: .secondary)
            }
            InteractiveStepList(steps: [
                "Plug wired headphones into the 3.5 mm jack; the output should switch automatically.",
                "Play the tone with Left, Right and Both; each side should be clean, without crackle.",
                "Wiggle the plug gently: audio should not cut out."
            ])
            InteractiveCheckRow(
                title: "Wired headphones detected as output",
                isDetected: outputDevice?.isHeadphones == true,
                detail: outputDevice?.isHeadphones == true ? outputDevice?.name : nil
            )
            Toggle("My wired headphones are the output but were not detected automatically", isOn: $headphonesConfirmedManually)
                .toggleStyle(.checkbox)
                .font(.callout)
            ManualVerdictBar(
                test: .headphoneOutput,
                evidence: headphoneEvidence,
                passEnabled: headphoneDevice != nil || (headphonesConfirmedManually && anyToneDevice != nil),
                passRequirement: "Pass unlocks after a tone plays while wired headphones are the output."
            )
        }
    }

    // MARK: Microphone

    private var microphoneCard: some View {
        InspectorCard(title: "Microphone", systemImage: "mic", status: nil) {
            switch mic.authorization {
            case .authorized:
                microphoneControls
            case .notDetermined:
                Text("MacInspect Pro needs microphone access to record a 5-second sample. The audio stays in memory and is discarded when you leave this screen.")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Allow Microphone Access") {
                    Task { await mic.requestAccess() }
                }
                .buttonStyle(.borderedProminent)
            default:
                InteractiveNotice(message: "Microphone access is denied. \(PrivacySettingsLink.microphone.instructions)", systemImage: "mic.slash")
                Text("Until access is granted this test remains NOT TESTED.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button("Open Privacy Settings") { PrivacySettingsLink.microphone.open() }
            }
            ManualVerdictBar(
                test: .microphoneRecording,
                evidence: microphoneEvidence,
                passEnabled: mic.peakDBFS != nil && mic.hasPlayedBack,
                passRequirement: "Pass unlocks after you record a sample and play it back."
            )
        }
    }

    @ViewBuilder private var microphoneControls: some View {
        InteractiveStepList(steps: [
            "Speak normally about 30 cm from the Mac and press Record (stops after 5 s).",
            "Play the recording back and listen for muffled, distorted or very quiet sound.",
            "A healthy microphone peaks well above −40 dBFS when you speak."
        ])
        HStack(spacing: Spacing.md) {
            Button {
                if mic.phase == .recording { mic.stopRecording() } else { mic.startRecording() }
            } label: {
                Label(mic.phase == .recording ? "Stop" : "Record 5 s", systemImage: mic.phase == .recording ? "stop.fill" : "record.circle")
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            Button {
                if mic.phase == .playing { mic.stopPlayback() } else { mic.play() }
            } label: {
                Label(mic.phase == .playing ? "Stop Playback" : "Play Back", systemImage: mic.phase == .playing ? "stop.fill" : "play.fill")
            }
            .disabled(!mic.hasRecording || mic.phase == .recording)
            Spacer()
            Text(String(format: "%.1f s", mic.recordedSeconds))
                .font(.callout.monospacedDigit())
                .foregroundColor(.secondary)
        }
        AudioLevelMeter(dbfs: mic.phase == .recording ? mic.levelDBFS : MicrophoneTester.floorDBFS, floor: MicrophoneTester.floorDBFS)
            .frame(height: 10)
        HStack {
            Text("Input: \(mic.inputDeviceName ?? "Unknown")")
            Spacer()
            if let peak = mic.peakDBFS {
                Text(String(format: "Peak %.1f dBFS", peak)).font(.caption.monospacedDigit())
            }
        }
        .font(.caption)
        .foregroundColor(.secondary)
        if let error = mic.errorMessage {
            InteractiveNotice(message: error)
        }
    }

    // MARK: Evidence

    private func noteToneActivity() {
        guard tone.isPlaying, let device = outputDevice else { return }
        anyToneDevice = device.name
        if device.isHeadphones {
            headphoneDevice = device.name
        } else if !device.isBluetooth, device.transport == "Built-in" {
            switch tone.channel {
            case .left: leftSpeakerDevice = device.name
            case .right: rightSpeakerDevice = device.name
            case .both: break
            }
        }
    }

    private func speakerEvidence(channel: String, device: String?) -> [Evidence] {
        guard let device else { return [] }
        return [Evidence("\(channel)-only tone played", "Yes"), Evidence("Output device", device)]
    }

    private var headphoneEvidence: [Evidence] {
        if let headphoneDevice {
            return [Evidence("Output device", headphoneDevice), Evidence("Headphones detected automatically", "Yes")]
        }
        if headphonesConfirmedManually, let anyToneDevice {
            return [Evidence("Output device", anyToneDevice), Evidence("Headphones detected automatically", "No (confirmed by inspector)")]
        }
        return []
    }

    private var microphoneEvidence: [Evidence] {
        guard let peak = mic.peakDBFS else { return [] }
        return [
            Evidence("Input device", mic.inputDeviceName ?? "Unknown"),
            Evidence("Peak level", String(format: "%.1f dBFS", peak)),
            Evidence("Recording length", String(format: "%.1f s", mic.recordedSeconds)),
            Evidence("Played back", mic.hasPlayedBack ? "Yes" : "No"),
            Evidence("Storage", "Memory only; never saved or uploaded")
        ]
    }
}

/// Horizontal dBFS meter: green, then yellow above −18 dBFS, red above −6 dBFS.
private struct AudioLevelMeter: View {
    let dbfs: Double
    let floor: Double

    var body: some View {
        GeometryReader { geometry in
            let fraction = max(0, min(1, (dbfs - floor) / -floor))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(dbfs > -6 ? Color.red : (dbfs > -18 ? Color.yellow : Color.green))
                    .frame(width: geometry.size.width * CGFloat(fraction))
                    .animation(.linear(duration: 0.05), value: fraction)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Input level")
        .accessibilityValue(String(format: "%.0f dBFS", dbfs))
    }
}
