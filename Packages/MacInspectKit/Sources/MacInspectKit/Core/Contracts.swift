import Foundation

/// Collects raw facts. Implemented by `LiveSnapshotProvider` (real probes) and `DemoSnapshotProvider` (simulated).
public protocol SnapshotProvider: Sendable {
    var isSimulated: Bool { get }
    func collect(progress: @escaping @Sendable (String) -> Void) async -> SystemSnapshot
}

public enum BenchmarkKind: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case cpuSingleCore, cpuMultiCore, memoryBandwidth, diskWrite, diskRead, gpuMetal, stability

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cpuSingleCore: "CPU Single-Core"
        case .cpuMultiCore: "CPU Multi-Core"
        case .memoryBandwidth: "Memory Bandwidth"
        case .diskWrite: "SSD Sequential Write"
        case .diskRead: "SSD Sequential Read"
        case .gpuMetal: "GPU Metal Compute"
        case .stability: "Sustained Performance"
        }
    }
}

public struct BenchmarkConfiguration: Codable, Sendable, Hashable {
    /// User-controlled duration, clamped by runners to `allowedDuration`.
    public var durationSeconds: Double
    public var diskTestSizeMB: Int

    public static let allowedDuration: ClosedRange<Double> = 3...60
    public static let allowedDiskSizeMB: ClosedRange<Int> = 128...2048

    public init(durationSeconds: Double = 8, diskTestSizeMB: Int = 512) {
        self.durationSeconds = min(max(durationSeconds, Self.allowedDuration.lowerBound), Self.allowedDuration.upperBound)
        self.diskTestSizeMB = min(max(diskTestSizeMB, Self.allowedDiskSizeMB.lowerBound), Self.allowedDiskSizeMB.upperBound)
    }
}

public struct BenchmarkResult: Codable, Sendable, Identifiable, Hashable {
    public var id: BenchmarkKind { kind }
    public var kind: BenchmarkKind
    /// Primary score/throughput.
    public var value: Double
    public var unit: String
    public var durationSeconds: Double
    /// Per-interval samples for charts (same unit as `value`).
    public var samples: [Double]
    public var thermalStart: ThermalLevel
    public var thermalEnd: ThermalLevel
    public var notes: [String]
    public var isSimulated: Bool
    public var timestamp: Date

    public init(
        kind: BenchmarkKind, value: Double, unit: String, durationSeconds: Double, samples: [Double] = [],
        thermalStart: ThermalLevel = .unknown, thermalEnd: ThermalLevel = .unknown, notes: [String] = [],
        isSimulated: Bool = false, timestamp: Date = Date()
    ) {
        self.kind = kind; self.value = value; self.unit = unit; self.durationSeconds = durationSeconds
        self.samples = samples; self.thermalStart = thermalStart; self.thermalEnd = thermalEnd
        self.notes = notes; self.isSimulated = isSimulated; self.timestamp = timestamp
    }
}

public enum BenchmarkError: Error, LocalizedError, Sendable {
    case unsupported(String)
    case insufficientDiskSpace(requiredBytes: UInt64, availableBytes: UInt64)
    case cancelled
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .unsupported(let reason): "Not supported: \(reason)"
        case .insufficientDiskSpace(let required, let available):
            "Not enough free space (needs \(ByteCountFormatter.string(fromByteCount: Int64(required), countStyle: .file)), has \(ByteCountFormatter.string(fromByteCount: Int64(available), countStyle: .file)))."
        case .cancelled: "Cancelled."
        case .failed(let reason): reason
        }
    }
}

/// Runs a single benchmark. Implemented by `LiveBenchmarkRunner` and `DemoBenchmarkRunner`.
public protocol BenchmarkRunning: Sendable {
    var isSimulated: Bool { get }
    func run(
        _ kind: BenchmarkKind,
        configuration: BenchmarkConfiguration,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> BenchmarkResult
}
