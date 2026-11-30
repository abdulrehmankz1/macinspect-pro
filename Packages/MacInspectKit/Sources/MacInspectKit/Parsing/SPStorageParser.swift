import Foundation

/// Physical drives from SPNVMeDataType and SPSerialATADataType.
public enum SPStorageParser {
    public static func parse(_ data: Data) -> [StorageDevice] {
        SystemProfilerDocument(data: data).map { parse($0) } ?? []
    }

    public static func parse(_ document: SystemProfilerDocument) -> [StorageDevice] {
        var devices: [StorageDevice] = []
        for controller in document.items(.nvme) ?? [] {
            for drive in ProfilerValue.children(of: controller) {
                if let parsed = makeDevice(from: drive, protocolName: "NVMe", trimKey: "spnvme_trim_support") {
                    devices.append(parsed)
                }
            }
        }
        for controller in document.items(.serialATA) ?? [] {
            for drive in ProfilerValue.children(of: controller) {
                if let parsed = makeDevice(from: drive, protocolName: "SATA", trimKey: "spsata_trim_support") {
                    devices.append(parsed)
                }
            }
        }
        var seen = Set<String>()
        return devices.filter { device in
            guard let bsd = device.bsdName else { return true }
            return seen.insert(bsd).inserted
        }
    }

    private static func makeDevice(from drive: [String: Any], protocolName: String, trimKey: String) -> StorageDevice? {
        let model = ProfilerValue.string(drive["device_model"])
        guard let name = ProfilerValue.string(drive["_name"]) ?? model else { return nil }
        let capacity = ProfilerValue.uint64(drive["size_in_bytes"])
            ?? ProfilerValue.string(drive["size"]).flatMap(ProfilerValue.decimalBytes)
        let detachable = ProfilerValue.bool(drive["detachable_drive"])
        return StorageDevice(
            name: name,
            model: model,
            capacityBytes: capacity,
            smartStatus: ProfilerValue.string(drive["smart_status"]),
            isInternal: detachable.map { !$0 },
            isSolidState: solidState(drive, protocolName: protocolName, model: model ?? name),
            protocolName: protocolName,
            trimSupported: ProfilerValue.bool(drive[trimKey]),
            bsdName: ProfilerValue.string(drive["bsd_name"])
        )
    }

    private static func solidState(_ drive: [String: Any], protocolName: String, model: String) -> Bool? {
        if protocolName == "NVMe" { return true }
        if let medium = ProfilerValue.string(drive["spsata_medium_type"])?.lowercased() {
            if medium.contains("ssd") || medium.contains("solid") { return true }
            if medium.contains("rotational") || medium.contains("hdd") { return false }
        }
        return model.uppercased().contains("SSD") ? true : nil
    }
}
