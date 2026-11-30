import Foundation

/// Wi-Fi hardware facts; network names and BSSIDs are deliberately never read.
public struct SPAirPortSummary: Sendable, Hashable {
    public var interfaceName: String?
    public var cardType: String?
    public var firmwareVersion: String?
    public var supportedPHYModes: String?
    public var isPoweredOn: Bool?
    public var isAssociated: Bool?

    public init() {}
}

public enum SPAirPortParser {
    public static func parse(_ data: Data) -> SPAirPortSummary? {
        SystemProfilerDocument(data: data).flatMap { parse($0) }
    }

    /// nil when no Wi-Fi interface is listed.
    public static func parse(_ document: SystemProfilerDocument) -> SPAirPortSummary? {
        let interfaces = (document.items(.airPort) ?? []).flatMap {
            ProfilerValue.dictionaries($0["spairport_airport_interfaces"])
        }
        let wifi = interfaces.first { $0["spairport_card_type"] != nil }
            ?? interfaces.first { ProfilerValue.string($0["_name"])?.hasPrefix("en") == true }
        guard let wifi else { return nil }

        var summary = SPAirPortSummary()
        summary.interfaceName = ProfilerValue.string(wifi["_name"])
        summary.cardType = ProfilerValue.string(wifi["spairport_card_type"])
        summary.firmwareVersion = ProfilerValue.string(wifi["spairport_firmware_version"])
        summary.supportedPHYModes = ProfilerValue.string(wifi["spairport_supported_phymodes"])

        if let status = ProfilerValue.string(wifi["spairport_status_information"])?.lowercased() {
            if status.hasSuffix("connected") && !status.hasSuffix("disconnected") {
                summary.isPoweredOn = true
                summary.isAssociated = true
            } else if status.hasSuffix("off") {
                summary.isPoweredOn = false
                summary.isAssociated = false
            } else if status.hasSuffix("disconnected") || status.hasSuffix("inactive") {
                summary.isAssociated = false
            }
        }
        return summary
    }
}
