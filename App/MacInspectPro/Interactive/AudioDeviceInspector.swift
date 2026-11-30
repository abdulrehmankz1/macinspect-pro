import CoreAudio
import Foundation

struct AudioOutputDevice: Equatable, Sendable {
    let name: String
    let transport: String
    let isBluetooth: Bool
    /// Wired headphones: built-in headphone data source, or a device named like headphones.
    let isHeadphones: Bool
}

/// Read-only CoreAudio queries for the current default devices.
enum AudioDeviceInspector {
    private static let headphonesDataSource: UInt32 = 0x6864_706E // 'hdpn'

    static func defaultOutput() -> AudioOutputDevice? {
        guard let device = defaultDevice(kAudioHardwarePropertyDefaultOutputDevice) else { return nil }
        let name = deviceName(device) ?? "Unknown output"
        let transportType = uint32(device, kAudioDevicePropertyTransportType) ?? 0
        let isBluetooth = transportType == UInt32(kAudioDeviceTransportTypeBluetooth)
            || transportType == UInt32(kAudioDeviceTransportTypeBluetoothLE)
        let dataSource = uint32(device, kAudioDevicePropertyDataSource, scope: kAudioDevicePropertyScopeOutput)
        let namedHeadphones = name.localizedCaseInsensitiveContains("headphone")
        return AudioOutputDevice(
            name: name,
            transport: transportName(transportType),
            isBluetooth: isBluetooth,
            isHeadphones: !isBluetooth && (dataSource == headphonesDataSource || namedHeadphones)
        )
    }

    static func defaultInputName() -> String? {
        defaultDevice(kAudioHardwarePropertyDefaultInputDevice).flatMap(deviceName)
    }

    private static func defaultDevice(_ selector: AudioObjectPropertySelector) -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var device = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != 0 ? device : nil
    }

    private static func deviceName(_ device: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name)
        guard status == noErr, let name else { return nil }
        return name.takeRetainedValue() as String
    }

    private static func uint32(
        _ device: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> UInt32? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value)
        return status == noErr ? value : nil
    }

    private static func transportName(_ type: UInt32) -> String {
        switch type {
        case UInt32(kAudioDeviceTransportTypeBuiltIn): "Built-in"
        case UInt32(kAudioDeviceTransportTypeUSB): "USB"
        case UInt32(kAudioDeviceTransportTypeBluetooth), UInt32(kAudioDeviceTransportTypeBluetoothLE): "Bluetooth"
        case UInt32(kAudioDeviceTransportTypeHDMI): "HDMI"
        case UInt32(kAudioDeviceTransportTypeDisplayPort): "DisplayPort"
        case UInt32(kAudioDeviceTransportTypeThunderbolt): "Thunderbolt"
        case UInt32(kAudioDeviceTransportTypeAirPlay): "AirPlay"
        case UInt32(kAudioDeviceTransportTypeVirtual): "Virtual"
        case UInt32(kAudioDeviceTransportTypeAggregate): "Aggregate"
        default: "Other"
        }
    }
}
