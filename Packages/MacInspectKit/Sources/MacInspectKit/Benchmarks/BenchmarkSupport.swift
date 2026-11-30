import Foundation

/// Thread-safe one-way flag used for cancellation and worker stop signals.
final class BenchFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    func set() {
        lock.lock()
        value = true
        lock.unlock()
    }

    var isSet: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

/// Lock-protected work counter; the checksum keeps workload results observable so they cannot be optimized away.
final class BenchCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var units: Double = 0
    private var checksum: UInt64 = 0

    func add(_ amount: Double) {
        lock.lock()
        units += amount
        lock.unlock()
    }

    func absorb(_ token: UInt64) {
        lock.lock()
        checksum ^= token
        lock.unlock()
    }

    var total: Double {
        lock.lock()
        defer { lock.unlock() }
        return units
    }

    var digest: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return checksum
    }
}

/// Sendable wrapper so worker threads can signal completion without capturing a DispatchGroup directly.
final class BenchWorkerGroup: @unchecked Sendable {
    private let group = DispatchGroup()

    func enter() { group.enter() }
    func leave() { group.leave() }
    func wait() { group.wait() }
}

/// Everything a blocking benchmark body needs: time box, cancellation and progress reporting.
struct BenchContext: Sendable {
    let duration: Double
    let cancellation: BenchFlag
    let progress: @Sendable (Double) -> Void
    /// Set once a loop stopped early because the Mac reached a critical thermal state.
    var thermalStop = BenchFlag()

    func checkCancelled() throws {
        if cancellation.isSet { throw BenchmarkError.cancelled }
    }

    func report(_ fraction: Double) {
        progress(min(max(fraction, 0), 1))
    }

    /// True (and remembered) when the loop should stop to protect the hardware.
    func shouldStopForThermal() -> Bool {
        guard ProcessInfo.processInfo.thermalState == .critical else { return false }
        thermalStop.set()
        return true
    }
}

enum BenchClock {
    static func now() -> Double { ProcessInfo.processInfo.systemUptime }
}

enum BenchThread {
    /// Runs CPU-heavy work on a dedicated thread so the cooperative pool is never blocked; task cancellation sets the flag.
    static func run<T: Sendable>(
        qos: QualityOfService = .userInitiated,
        _ body: @escaping @Sendable (BenchFlag) throws -> T
    ) async throws -> T {
        let flag = BenchFlag()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, any Error>) in
                let thread = Thread {
                    do {
                        continuation.resume(returning: try body(flag))
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
                thread.qualityOfService = qos
                thread.name = "MacInspectPro.Benchmark"
                thread.start()
            }
        } onCancel: {
            flag.set()
        }
    }
}

/// Converts cumulative work into per-interval throughput samples.
struct BenchRecorder {
    let start: Double
    let interval: Double
    private(set) var samples: [Double] = []
    private var lastTime: Double
    private var lastUnits: Double = 0

    init(start: Double = BenchClock.now(), interval: Double = 0.5) {
        self.start = start
        self.interval = interval
        self.lastTime = start
    }

    func elapsed(at now: Double = BenchClock.now()) -> Double { now - start }

    mutating func update(totalUnits: Double, now: Double = BenchClock.now()) {
        guard now - lastTime >= interval else { return }
        append(totalUnits: totalUnits, now: now)
    }

    /// Closes the final partial interval when it is long enough to be meaningful.
    mutating func finish(totalUnits: Double, now: Double = BenchClock.now()) {
        if now - lastTime >= interval / 2 || samples.isEmpty, now > lastTime {
            append(totalUnits: totalUnits, now: now)
        }
    }

    private mutating func append(totalUnits: Double, now: Double) {
        samples.append((totalUnits - lastUnits) / (now - lastTime))
        lastUnits = totalUnits
        lastTime = now
    }
}

struct BenchSamplingOutcome: Sendable {
    var samples: [Double]
    var totalUnits: Double
    var elapsed: Double
}

enum BenchSampler {
    /// Polls a cumulative counter until the time box expires, reporting progress and honoring cancellation.
    static func observe(context: BenchContext, read: () -> Double) throws -> BenchSamplingOutcome {
        var recorder = BenchRecorder()
        while true {
            Thread.sleep(forTimeInterval: 0.05)
            try context.checkCancelled()
            let now = BenchClock.now()
            let elapsed = recorder.elapsed(at: now)
            context.report(elapsed / context.duration)
            if elapsed >= context.duration || context.shouldStopForThermal() {
                let total = read()
                recorder.finish(totalUnits: total, now: now)
                return BenchSamplingOutcome(samples: recorder.samples, totalUnits: total, elapsed: elapsed)
            }
            recorder.update(totalUnits: read(), now: now)
        }
    }
}

enum BenchThermal {
    static let criticalStopNote = "Stopped early: thermal state critical"

    static func current() -> ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: .nominal
        case .fair: .fair
        case .serious: .serious
        case .critical: .critical
        @unknown default: .unknown
        }
    }
}

enum BenchMath {
    static func mean(_ values: some Collection<Double>) -> Double {
        values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
    }
}
