import Foundation
import IOKit

public enum GPUProbe {
    /// Apple Silicon GPU core count from the `AGXAccelerator` IORegistry entry; nil on Intel or when unavailable.
    public static func appleGPUCoreCount() -> Int? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AGXAccelerator"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            let property = IORegistryEntryCreateCFProperty(entry, "gpu-core-count" as CFString, kCFAllocatorDefault, 0)
            IOObjectRelease(entry)
            if let count = property?.takeRetainedValue() as? NSNumber, count.intValue > 0 {
                return count.intValue
            }
            entry = IOIteratorNext(iterator)
        }
        return nil
    }
}
