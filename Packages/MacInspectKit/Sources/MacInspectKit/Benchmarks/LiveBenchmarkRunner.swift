import Foundation

/// Runs real, time-boxed, cancellable benchmarks on dedicated threads. All temporary files are removed afterwards.
public struct LiveBenchmarkRunner: BenchmarkRunning {
    public var isSimulated: Bool { false }

    public init() {}

    public func run(
        _ kind: BenchmarkKind,
        configuration: BenchmarkConfiguration,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> BenchmarkResult {
        if Task.isCancelled { throw BenchmarkError.cancelled }
        // Re-clamp here: the configuration is a public, mutable value and may bypass its initializer.
        let durationRange = BenchmarkConfiguration.allowedDuration
        let sizeRange = BenchmarkConfiguration.allowedDiskSizeMB
        let requested = configuration.durationSeconds.isFinite ? configuration.durationSeconds : durationRange.lowerBound
        let duration = min(max(requested, durationRange.lowerBound), durationRange.upperBound)
        let diskSizeMB = min(max(configuration.diskTestSizeMB, sizeRange.lowerBound), sizeRange.upperBound)
        let thermalStop = BenchFlag()
        progress(0)
        var result: BenchmarkResult = try await BenchThread.run { (flag: BenchFlag) throws -> BenchmarkResult in
            let context = BenchContext(duration: duration, cancellation: flag, progress: progress, thermalStop: thermalStop)
            switch kind {
            case .cpuSingleCore, .cpuMultiCore: return try CPUBenchmark.run(kind: kind, context: context)
            case .stability: return try CPUBenchmark.runStability(context: context)
            case .memoryBandwidth: return try MemoryBenchmark.run(context: context)
            case .diskWrite, .diskRead: return try DiskBenchmark.run(kind: kind, sizeMB: diskSizeMB, context: context)
            case .gpuMetal: return try MetalBenchmark.run(context: context)
            }
        }
        if Task.isCancelled { throw BenchmarkError.cancelled }
        if thermalStop.isSet { result.notes.append(BenchThermal.criticalStopNote) }
        return result
    }
}
