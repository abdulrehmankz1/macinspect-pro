import Foundation
import IOKit
import IOKit.ps

public enum BatteryProbe {
    /// Reads `AppleSmartBattery`; nil when the Mac has no battery service.
    public static func read(errors: inout [String], isAppleSilicon: Bool = false) -> BatteryInfo? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var unmanaged: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &unmanaged, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let properties = unmanaged?.takeRetainedValue() as? [String: Any] else {
            errors.append("Battery: IORegistry properties could not be read.")
            return nil
        }
        return BatteryRegistryParser.parse(properties, adapter: adapterDetails(), isAppleSilicon: isAppleSilicon)
    }

    /// Details of the connected power adapter (Watts, Name); nil when none is connected.
    public static func adapterDetails() -> [String: Any]? {
        guard let details = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() else { return nil }
        return details as? [String: Any]
    }
}
