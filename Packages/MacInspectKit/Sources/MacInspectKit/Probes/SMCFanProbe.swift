import Foundation
import IOKit

public struct FanProbeResult: Sendable, Hashable {
    public var supported: Bool
    public var fans: [FanReading]
    public var error: String?

    public init(supported: Bool, fans: [FanReading] = [], error: String? = nil) {
        self.supported = supported; self.fans = fans; self.error = error
    }
}

/// Reads fan speeds through the AppleSMC user client. Only key-info and read-key commands are issued; nothing is written.
public enum SMCFanProbe {
    static let rpmRange: ClosedRange<Double> = 0...20_000

    /// Drops non-finite readings and clamps the rest to a physically plausible fan speed.
    static func sanitizedRPM(_ value: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        return Swift.min(Swift.max(value, rpmRange.lowerBound), rpmRange.upperBound)
    }

    public static func read() -> FanProbeResult {
        guard let smc = SMCReader() else {
            return FanProbeResult(supported: false, error: "Fans: the SMC could not be opened, so fan speeds are unavailable.")
        }
        defer { smc.close() }

        guard let countValue = smc.value(forKey: "FNum"), countValue >= 0, countValue <= 8 else {
            return FanProbeResult(supported: false, error: "Fans: the SMC did not report a valid fan count.")
        }
        let count = Int(countValue)
        var fans: [FanReading] = []
        for index in 0..<count {
            guard let actual = sanitizedRPM(smc.value(forKey: "F\(index)Ac")) else { continue }
            fans.append(FanReading(
                index: index,
                currentRPM: actual,
                minRPM: sanitizedRPM(smc.value(forKey: "F\(index)Mn")),
                maxRPM: sanitizedRPM(smc.value(forKey: "F\(index)Mx"))
            ))
        }
        let error = fans.count < count ? "Fans: \(count - fans.count) of \(count) fan speeds could not be read." : nil
        return FanProbeResult(supported: true, fans: fans, error: error)
    }
}

/// Minimal read-only AppleSMC client using the 80-byte SMCKeyData_t layout.
final class SMCReader {
    private enum Layout {
        static let size = 80
        static let key = 0
        static let keyInfoDataSize = 28
        static let keyInfoDataType = 32
        static let result = 40
        static let command = 42
        static let bytes = 48
        static let maxBytes = 32
    }

    private static let handleYPCEventSelector: UInt32 = 2
    private static let readKeyCommand: UInt8 = 5
    private static let getKeyInfoCommand: UInt8 = 9

    private var connection: io_connect_t = 0

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard let task = Self.currentTaskPort() else { return nil }
        var opened: io_connect_t = 0
        guard IOServiceOpen(service, task, 0, &opened) == KERN_SUCCESS, opened != 0 else { return nil }
        connection = opened
    }

    func close() {
        guard connection != 0 else { return }
        IOServiceClose(connection)
        connection = 0
    }

    deinit {
        close()
    }

    func value(forKey key: String) -> Double? {
        guard let code = SMCValueDecoder.fourCharCode(key),
              let info = keyInfo(code),
              let bytes = readBytes(code, size: info.size) else { return nil }
        return SMCValueDecoder.decode(bytes, dataType: info.type)
    }

    private func keyInfo(_ key: UInt32) -> (size: UInt32, type: UInt32)? {
        var input = [UInt8](repeating: 0, count: Layout.size)
        Self.store(key, at: Layout.key, in: &input)
        input[Layout.command] = Self.getKeyInfoCommand
        guard let output = call(input), output[Layout.result] == 0 else { return nil }
        let size = Self.load(output, at: Layout.keyInfoDataSize)
        guard size > 0, size <= UInt32(Layout.maxBytes) else { return nil }
        return (size, Self.load(output, at: Layout.keyInfoDataType))
    }

    private func readBytes(_ key: UInt32, size: UInt32) -> [UInt8]? {
        var input = [UInt8](repeating: 0, count: Layout.size)
        Self.store(key, at: Layout.key, in: &input)
        Self.store(size, at: Layout.keyInfoDataSize, in: &input)
        input[Layout.command] = Self.readKeyCommand
        guard let output = call(input), output[Layout.result] == 0 else { return nil }
        return Array(output[Layout.bytes..<(Layout.bytes + Int(size))])
    }

    private func call(_ input: [UInt8]) -> [UInt8]? {
        guard connection != 0 else { return nil }
        var output = [UInt8](repeating: 0, count: Layout.size)
        var outputSize = Layout.size
        let port = connection
        let status = input.withUnsafeBytes { inputBuffer in
            output.withUnsafeMutableBytes { outputBuffer in
                IOConnectCallStructMethod(
                    port, Self.handleYPCEventSelector,
                    inputBuffer.baseAddress, Layout.size,
                    outputBuffer.baseAddress, &outputSize
                )
            }
        }
        return status == KERN_SUCCESS ? output : nil
    }

    private static func store(_ value: UInt32, at offset: Int, in buffer: inout [UInt8]) {
        buffer.withUnsafeMutableBytes { $0.storeBytes(of: value, toByteOffset: offset, as: UInt32.self) }
    }

    private static func load(_ buffer: [UInt8], at offset: Int) -> UInt32 {
        buffer.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }

    /// Reads `mach_task_self_` through dlsym to avoid touching a C global from Swift 6 strict-concurrency code.
    private static func currentTaskPort() -> mach_port_t? {
        guard let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2),
              let symbol = dlsym(defaultHandle, "mach_task_self_") else { return nil }
        let port = symbol.load(as: mach_port_t.self)
        return port == 0 ? nil : port
    }
}
