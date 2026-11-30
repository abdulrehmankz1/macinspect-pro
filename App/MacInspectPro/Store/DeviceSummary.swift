import Foundation
import MacInspectKit

/// Human-readable headline facts about the inspected Mac.
struct DeviceSummary: Hashable {
    let modelName: String
    let modelIdentifier: String?
    let year: Int?
    let chip: String?
    let cpu: String?
    let gpu: String?
    let memory: String?
    let storage: String?
    let batteryHealthPercent: Int?
    let cycleCount: Int?
    let osVersion: String?
    let serialNumber: String?

    init(snapshot: SystemSnapshot, spec: MacModelSpec?) {
        let hardware = snapshot.hardware
        modelName = spec?.marketingName ?? hardware.modelName ?? "Unidentified Mac"
        modelIdentifier = hardware.modelIdentifier
        year = spec?.year
        chip = hardware.chipName ?? hardware.cpuBrand
        cpu = Self.cpuDescription(hardware)
        if let cores = hardware.gpuCoreCount {
            gpu = "\(cores)-core GPU"
        } else {
            gpu = hardware.gpuName
        }
        memory = hardware.memoryBytes.map { "\($0 / 1_073_741_824) GB" + (hardware.memoryType.map { " \($0)" } ?? "") }
        storage = Self.storageCapacity(snapshot.storage).map { Format.bytes($0) }
        batteryHealthPercent = Self.batteryHealth(snapshot.battery)
        cycleCount = snapshot.battery.isPresent ? snapshot.battery.cycleCount : nil
        osVersion = hardware.osVersion.map { version in hardware.osBuild.map { "macOS \(version) (\($0))" } ?? "macOS \(version)" }
        serialNumber = hardware.serialNumber
    }

    static func cpuDescription(_ hardware: HardwareInfo) -> String? {
        if let p = hardware.performanceCores, let e = hardware.efficiencyCores {
            return "\(p + e) cores (\(p)P + \(e)E)"
        }
        if let cores = hardware.cpuPhysicalCores {
            let threads = hardware.cpuLogicalCores.map { $0 != cores ? ", \($0) threads" : "" } ?? ""
            return "\(cores) cores\(threads)"
        }
        return nil
    }

    static func storageCapacity(_ storage: StorageInfo) -> UInt64? {
        let device = storage.devices.first { $0.isInternal == true } ?? storage.devices.first
        return device?.capacityBytes ?? storage.bootVolume?.totalBytes
    }

    static func batteryHealth(_ battery: BatteryInfo) -> Int? {
        guard battery.isPresent else { return nil }
        if let reported = battery.reportedMaxCapacityPercent { return reported }
        guard let max = battery.maxCapacitymAh, let design = battery.designCapacitymAh, design > 0 else { return nil }
        let ratio = Double(max) / Double(design) * 100
        return ratio.isFinite ? Int(Swift.min(Swift.max(ratio, 0), 200).rounded()) : nil
    }
}
