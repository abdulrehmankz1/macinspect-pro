import Foundation

public enum VolumeProbe {
    /// Capacity of the startup volume; available space uses the "important usage" figure Finder shows.
    public static func bootVolume() -> VolumeInfo? {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey, .volumeLocalizedFormatDescriptionKey
        ]
        guard let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity, total > 0 else { return nil }

        let available: UInt64?
        if let important = values.volumeAvailableCapacityForImportantUsage, important > 0 {
            available = UInt64(important)
        } else if let plain = values.volumeAvailableCapacity, plain >= 0 {
            available = UInt64(plain)
        } else {
            available = nil
        }
        guard let available else { return nil }

        return VolumeInfo(
            name: values.volumeName ?? "/",
            totalBytes: UInt64(total),
            availableBytes: available,
            fileSystem: values.volumeLocalizedFormatDescription
        )
    }
}
