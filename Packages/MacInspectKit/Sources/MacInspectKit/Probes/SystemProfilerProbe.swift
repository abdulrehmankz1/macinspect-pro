import Foundation

public struct SystemProfilerBatchResult: Sendable, Hashable {
    public var types: [SystemProfilerDataType]
    /// Optional batches (types that exist only on some macOS versions) never produce collection errors.
    public var isOptional: Bool
    public var result: CommandResult

    public init(types: [SystemProfilerDataType], isOptional: Bool, result: CommandResult) {
        self.types = types; self.isOptional = isOptional; self.result = result
    }
}

/// Runs system_profiler in concurrent batches; version-specific types are isolated so they cannot spoil the main batch.
public enum SystemProfilerProbe {
    public static let hardwareTypes: [SystemProfilerDataType] = [
        .hardware, .memory, .power, .nvme, .serialATA, .displays, .thunderbolt, .cardReader, .configurationProfile, .iBridge
    ]
    public static let wirelessTypes: [SystemProfilerDataType] = [.airPort, .bluetooth]

    /// Raw results are Sendable so they can cross task boundaries; decode them with `document(from:errors:)`.
    public static func run() async -> [SystemProfilerBatchResult] {
        // `basic` keeps the serial number (omitted by `mini`) while avoiding the slow `full` scans.
        async let hardware = batch(hardwareTypes, optional: false, timeout: 90)
        async let wireless = batch(wirelessTypes, optional: false, timeout: 60)
        async let usbLegacy = batch([.usb], optional: true, timeout: 45)
        async let usbHost = batch([.usbHost], optional: true, timeout: 45)
        return await [hardware, wireless, usbLegacy, usbHost]
    }

    public static func document(from batches: [SystemProfilerBatchResult], errors: inout [String]) -> SystemProfilerDocument {
        var document = SystemProfilerDocument()
        for entry in batches {
            if let parsed = SystemProfilerDocument(data: entry.result.stdoutData) {
                document = document.merging(parsed)
            } else if !entry.isOptional {
                let label = "system_profiler " + entry.types.map(\.rawValue).joined(separator: " ")
                errors.append(entry.result.failureDescription(label))
            }
        }
        return document
    }

    private static func batch(_ types: [SystemProfilerDataType], optional: Bool, timeout: TimeInterval) async -> SystemProfilerBatchResult {
        let result = await CommandRunner.run(.systemProfiler(types, detailLevel: .basic), timeout: timeout)
        return SystemProfilerBatchResult(types: types, isOptional: optional, result: result)
    }
}
