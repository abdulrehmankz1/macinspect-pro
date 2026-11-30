import Foundation

enum MemoryBenchmark {
    static let maximumBufferBytes = 256 * 1_048_576

    /// Copies between two large buffers; bandwidth counts bytes read plus bytes written (STREAM "copy" convention).
    static func run(context: BenchContext) throws -> BenchmarkResult {
        let thermalStart = BenchThermal.current()
        let physical = ProcessInfo.processInfo.physicalMemory
        let size = Int(min(UInt64(maximumBufferBytes), physical / 16)) & ~4095
        guard size >= 16 * 1_048_576 else { throw BenchmarkError.unsupported("Not enough physical memory for the bandwidth test") }
        guard let first = malloc(size) else { throw BenchmarkError.failed("Could not allocate the memory test buffer") }
        defer { free(first) }
        guard let second = malloc(size) else { throw BenchmarkError.failed("Could not allocate the memory test buffer") }
        defer { free(second) }
        memset(first, 0x5A, size)
        memset(second, 0xA5, size)

        let counter = BenchCounter()
        var recorder = BenchRecorder()
        var source = UnsafeRawPointer(first)
        var destination = second
        var bytesMoved: Double = 0
        var checksum: UInt64 = 0
        var pass = 0
        while true {
            try context.checkCancelled()
            memcpy(destination, source, size)
            checksum &+= UInt64(destination.load(fromByteOffset: (pass &* 4099) % size, as: UInt8.self))
            bytesMoved += Double(size) * 2
            pass += 1
            exchange(&source, &destination)
            let now = BenchClock.now()
            let elapsed = recorder.elapsed(at: now)
            recorder.update(totalUnits: bytesMoved, now: now)
            context.report(elapsed / context.duration)
            if elapsed >= context.duration || context.shouldStopForThermal() {
                recorder.finish(totalUnits: bytesMoved, now: now)
                break
            }
        }
        counter.absorb(checksum)
        let elapsed = recorder.elapsed()
        let gigabytesPerSecond = elapsed > 0 ? bytesMoved / elapsed / 1e9 : 0
        context.report(1)
        return BenchmarkResult(
            kind: .memoryBandwidth, value: gigabytesPerSecond, unit: "GB/s", durationSeconds: elapsed,
            samples: recorder.samples.map { $0 / 1e9 }, thermalStart: thermalStart, thermalEnd: BenchThermal.current(),
            notes: [
                "Single-threaded copy between two \(size / 1_048_576) MB buffers (\(pass) passes).",
                "GB/s counts bytes read plus bytes written (1 GB = 10^9 bytes).",
                "Verifies bandwidth only; RAM cell errors need a dedicated boot-time memory tester."
            ]
        )
    }

    private static func exchange(_ source: inout UnsafeRawPointer, _ destination: inout UnsafeMutableRawPointer) {
        let previousSource = UnsafeMutableRawPointer(mutating: source)
        source = UnsafeRawPointer(destination)
        destination = previousSource
    }
}
