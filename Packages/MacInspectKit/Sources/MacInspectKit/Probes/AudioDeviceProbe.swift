import CoreAudio
import Foundation

public struct AudioDeviceSummary: Sendable, Hashable {
    public var name: String
    public var hasOutput: Bool
    public var hasInput: Bool
    public var isBuiltIn: Bool

    public init(name: String, hasOutput: Bool, hasInput: Bool, isBuiltIn: Bool) {
        self.name = name; self.hasOutput = hasOutput; self.hasInput = hasInput; self.isBuiltIn = isBuiltIn
    }
}

/// Enumerates CoreAudio devices; no microphone permission is needed to list them.
public enum AudioDeviceProbe {
    public static func devices() -> [AudioDeviceSummary]? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return nil }
        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        guard count > 0 else { return [] }

        var ids = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return nil }
        return ids.compactMap { (id: AudioObjectID) -> AudioDeviceSummary? in
            guard let label = deviceName(of: id) else { return nil }
            return AudioDeviceSummary(
                name: label,
                hasOutput: hasStreams(id, scope: kAudioObjectPropertyScopeOutput),
                hasInput: hasStreams(id, scope: kAudioObjectPropertyScopeInput),
                isBuiltIn: transportType(of: id) == UInt32(kAudioDeviceTransportTypeBuiltIn)
            )
        }
    }

    private static func deviceName(of id: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &name) { pointer in
            AudioObjectGetPropertyData(id, &address, 0, nil, &size, pointer)
        }
        guard status == noErr, let value = name?.takeRetainedValue() else { return nil }
        let text = value as String
        return text.isEmpty ? nil : text
    }

    private static func hasStreams(_ id: AudioObjectID, scope: AudioObjectPropertyScope) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func transportType(of id: AudioObjectID) -> UInt32? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &transport) == noErr else { return nil }
        return transport
    }
}
