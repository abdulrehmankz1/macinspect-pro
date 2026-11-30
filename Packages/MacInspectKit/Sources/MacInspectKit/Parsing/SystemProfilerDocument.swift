import Foundation

/// system_profiler data types the app is allowed to request.
public enum SystemProfilerDataType: String, Sendable, CaseIterable, Hashable {
    case hardware = "SPHardwareDataType"
    case memory = "SPMemoryDataType"
    case power = "SPPowerDataType"
    case nvme = "SPNVMeDataType"
    case serialATA = "SPSerialATADataType"
    case displays = "SPDisplaysDataType"
    case airPort = "SPAirPortDataType"
    case bluetooth = "SPBluetoothDataType"
    case thunderbolt = "SPThunderboltDataType"
    case usb = "SPUSBDataType"
    case usbHost = "SPUSBHostDataType"
    case cardReader = "SPCardReaderDataType"
    case configurationProfile = "SPConfigurationProfileDataType"
    case iBridge = "SPiBridgeDataType"
}

/// Decoded `system_profiler -json` output. Not Sendable: build and consume it within one task.
public struct SystemProfilerDocument {
    public private(set) var root: [String: Any]

    public init(root: [String: Any] = [:]) {
        self.root = root
    }

    /// Returns nil for empty or malformed JSON.
    public init?(data: Data) {
        guard !data.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any] else { return nil }
        self.root = root
    }

    /// Items for a data type; nil when the type is absent from the output, empty when present but empty.
    public func items(_ type: SystemProfilerDataType) -> [[String: Any]]? {
        guard let value = root[type.rawValue] else { return nil }
        return ProfilerValue.dictionaries(value)
    }

    public func contains(_ type: SystemProfilerDataType) -> Bool {
        root[type.rawValue] != nil
    }

    /// Combines documents from several system_profiler calls; existing keys win.
    public func merging(_ other: SystemProfilerDocument) -> SystemProfilerDocument {
        SystemProfilerDocument(root: root.merging(other.root) { current, _ in current })
    }
}
