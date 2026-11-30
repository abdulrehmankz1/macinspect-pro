import Foundation

public struct SPPortsSummary: Sendable, Hashable {
    /// nil when SPThunderboltDataType was not returned.
    public var thunderboltBusCount: Int?
    /// External devices on Thunderbolt/USB; Mac-internal USB devices are excluded.
    public var devices: [ConnectedDevice]

    public init(thunderboltBusCount: Int? = nil, devices: [ConnectedDevice] = []) {
        self.thunderboltBusCount = thunderboltBusCount; self.devices = devices
    }
}

/// Thunderbolt buses plus devices from SPThunderboltDataType, SPUSBDataType and SPUSBHostDataType (macOS 14+).
public enum SPPortsParser {
    public static func parse(_ data: Data) -> SPPortsSummary {
        SystemProfilerDocument(data: data).map { parse($0) } ?? SPPortsSummary()
    }

    public static func parse(_ document: SystemProfilerDocument) -> SPPortsSummary {
        var summary = SPPortsSummary()
        var devices: [ConnectedDevice] = []

        if let buses = document.items(.thunderbolt) {
            summary.thunderboltBusCount = buses.count
            for bus in buses {
                collectThunderbolt(ProfilerValue.children(of: bus), into: &devices)
            }
        }
        for dataType in [SystemProfilerDataType.usb, .usbHost] {
            for bus in document.items(dataType) ?? [] {
                collectUSB(ProfilerValue.children(of: bus), into: &devices)
            }
        }

        var seen = Set<String>()
        summary.devices = devices.filter { seen.insert("\($0.bus)|\($0.name)|\($0.detail ?? "")").inserted }
        return summary
    }

    private static func collectThunderbolt(_ items: [[String: Any]], into devices: inout [ConnectedDevice]) {
        for item in items {
            if let name = ProfilerValue.string(item["device_name_key"]) ?? ProfilerValue.string(item["_name"]) {
                devices.append(ConnectedDevice(name: name, bus: "Thunderbolt", detail: ProfilerValue.string(item["vendor_name_key"])))
            }
            collectThunderbolt(ProfilerValue.children(of: item), into: &devices)
        }
    }

    private static func collectUSB(_ items: [[String: Any]], into devices: inout [ConnectedDevice]) {
        for item in items {
            let builtIn = ProfilerValue.bool(item["Built-in_Device"])
                ?? ProfilerValue.bool(item["USBDeviceKeyBuiltIn"])
                ?? ProfilerValue.bool(item["built_in"])
            let name = ProfilerValue.string(item["USBDeviceKeyProductName"]) ?? ProfilerValue.string(item["_name"])
            if builtIn != true, let name {
                let vendor = ProfilerValue.string(item["manufacturer"]) ?? ProfilerValue.string(item["USBDeviceKeyVendorName"])
                devices.append(ConnectedDevice(name: name, bus: "USB", detail: vendor))
            }
            collectUSB(ProfilerValue.children(of: item), into: &devices)
        }
    }
}
