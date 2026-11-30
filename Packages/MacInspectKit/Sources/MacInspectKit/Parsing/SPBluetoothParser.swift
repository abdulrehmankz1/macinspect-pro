import Foundation

public enum SPBluetoothParser {
    public static func parse(_ data: Data) -> BluetoothInfo? {
        SystemProfilerDocument(data: data).flatMap { parse($0) }
    }

    /// Handles the macOS 12+ "controller_properties" layout and the older "local_device_title" layout.
    public static func parse(_ document: SystemProfilerDocument) -> BluetoothInfo? {
        guard let items = document.items(.bluetooth) else { return nil }
        guard let item = items.first else { return BluetoothInfo(hardwarePresent: false) }

        if let controller = ProfilerValue.dictionary(item["controller_properties"]) {
            let connected = deviceCount(item["device_connected"])
            let notConnected = deviceCount(item["device_not_connected"])
            return BluetoothInfo(
                hardwarePresent: true,
                isPoweredOn: ProfilerValue.bool(controller["controller_state"]),
                chipset: ProfilerValue.string(controller["controller_chipset"]),
                firmwareVersion: ProfilerValue.string(controller["controller_firmwareVersion"]),
                connectedDeviceCount: connected,
                pairedDeviceCount: connected + notConnected
            )
        }

        if let local = ProfilerValue.dictionary(item["local_device_title"]) {
            let devices = ProfilerValue.dictionaries(item["device_title"]).flatMap { entry in
                entry.values.compactMap { $0 as? [String: Any] }
            }
            let connected = devices.filter { ProfilerValue.bool($0["device_isconnected"]) == true }.count
            let paired = devices.filter { ProfilerValue.bool($0["device_ispaired"]) != false }.count
            return BluetoothInfo(
                hardwarePresent: true,
                isPoweredOn: ProfilerValue.bool(local["general_power"]),
                chipset: ProfilerValue.string(local["general_chipset"]),
                firmwareVersion: ProfilerValue.string(local["general_fw_version"]),
                connectedDeviceCount: connected,
                pairedDeviceCount: paired
            )
        }
        return nil
    }

    /// Each list entry is a dictionary keyed by device name.
    private static func deviceCount(_ value: Any?) -> Int {
        guard let entries = value as? [Any] else { return 0 }
        return entries.reduce(0) { total, entry in
            total + ((entry as? [String: Any])?.count ?? 1)
        }
    }
}
