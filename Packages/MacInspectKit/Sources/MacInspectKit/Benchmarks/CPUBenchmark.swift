import Foundation

/// Deterministic integer + floating-point workload. One "op" is one xorshift64 step plus one fused multiply-add.
enum CPUWorkload {
    static let iterationsPerChunk = 1 << 18
    /// Converts chunks/s into the reported unit (millions of ops per second).
    static let chunkToMegaOps = Double(iterationsPerChunk) / 1_000_000
    static let unit = "Mops/s"

    @inline(never)
    static func chunk(seed: UInt64) -> UInt64 {
        var x = seed | 1
        var f = 1.0 + Double(seed & 0xFFFF) * 1e-6
        for _ in 0..<iterationsPerChunk {
            x ^= x << 13
            x ^= x >> 7
            x ^= x << 17
            f = f.addingProduct(Double(x & 0xFF), 1e-9) * 0.999_999_9
        }
        return x &+ f.bitPattern
    }
}

enum CPUBenchmark {
    /// Runs `workers` dedicated threads until the time box expires and samples aggregate throughput every 0.5 s.
    static func measure(workers: Int, context: BenchContext) throws -> BenchSamplingOutcome {
        let counter = BenchCounter()
        let stop = BenchFlag()
        let group = BenchWorkerGroup()
        for index in 0..<max(1, workers) {
            group.enter()
            let thread = Thread {
                var seed = UInt64(index + 1) &* 0x9E37_79B9_7F4A_7C15
                var checksum: UInt64 = 0
                while !stop.isSet {
                    checksum ^= CPUWorkload.chunk(seed: seed)
                    seed &+= 0x2545_F491_4F6C_DD1D
                    counter.add(1)
                }
                counter.absorb(checksum)
                group.leave()
            }
            thread.qualityOfService = .userInitiated
            thread.name = "MacInspectPro.CPUWorker.\(index)"
            thread.start()
        }
        defer {
            stop.set()
            group.wait()
        }
        var outcome = try BenchSampler.observe(context: context) { counter.total }
        outcome.samples = outcome.samples.map { $0 * CPUWorkload.chunkToMegaOps }
        return outcome
    }

    static func run(kind: BenchmarkKind, context: BenchContext) throws -> BenchmarkResult {
        let thermalStart = BenchThermal.current()
        let workers = kind == .cpuSingleCore ? 1 : ProcessInfo.processInfo.activeProcessorCount
        let outcome = try measure(workers: workers, context: context)
        let score = outcome.elapsed > 0 ? outcome.totalUnits / outcome.elapsed * CPUWorkload.chunkToMegaOps : 0
        var notes = [
            "Score = millions of xorshift64 + FMA operations per second (\(CPUWorkload.iterationsPerChunk) ops per work chunk).",
            "Worker threads: \(workers) of \(ProcessInfo.processInfo.activeProcessorCount) active logical CPUs."
        ]
        notes.append(contentsOf: thermalNotes(start: thermalStart))
        context.report(1)
        return BenchmarkResult(
            kind: kind, value: score, unit: CPUWorkload.unit, durationSeconds: outcome.elapsed,
            samples: outcome.samples, thermalStart: thermalStart, thermalEnd: BenchThermal.current(), notes: notes
        )
    }

    /// Sustained multi-core run; value is last-third average throughput as a percentage of the first third.
    static func runStability(context: BenchContext) throws -> BenchmarkResult {
        let thermalStart = BenchThermal.current()
        let workers = ProcessInfo.processInfo.activeProcessorCount
        let outcome = try measure(workers: workers, context: context)
        let samples = outcome.samples
        let third = max(1, samples.count / 3)
        let first = BenchMath.mean(samples.prefix(third))
        let last = BenchMath.mean(samples.suffix(third))
        let sustained = first > 0 ? last / first * 100 : 0
        var notes = [
            "Sustained throughput: first third \(String(format: "%.0f", first)) \(CPUWorkload.unit), last third \(String(format: "%.0f", last)) \(CPUWorkload.unit).",
            "Samples are per-interval multi-core throughput (\(CPUWorkload.unit)); 100% means no slowdown under load.",
            "Worker threads: \(workers)."
        ]
        if let peak = samples.max(), let low = samples.min(), peak > 0 {
            notes.append(String(format: "Lowest interval was %.0f%% of the peak.", low / peak * 100))
        }
        notes.append(contentsOf: thermalNotes(start: thermalStart))
        context.report(1)
        return BenchmarkResult(
            kind: .stability, value: sustained, unit: "% sustained", durationSeconds: outcome.elapsed,
            samples: samples, thermalStart: thermalStart, thermalEnd: BenchThermal.current(), notes: notes
        )
    }

    static func thermalNotes(start: ThermalLevel) -> [String] {
        let end = BenchThermal.current()
        guard end != start else { return ["Thermal state stayed \(start.rawValue)."] }
        return ["Thermal state changed from \(start.rawValue) to \(end.rawValue) during the run."]
    }
}
