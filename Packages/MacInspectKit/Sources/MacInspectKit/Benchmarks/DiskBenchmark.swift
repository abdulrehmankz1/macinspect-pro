import Darwin
import Foundation

enum DiskBenchmark {
    static let chunkBytes = 8 * 1_048_576

    /// Sequential uncached write or read of a temporary file that is unlinked as soon as it is opened.
    static func run(kind: BenchmarkKind, sizeMB: Int, context: BenchContext) throws -> BenchmarkResult {
        let thermalStart = BenchThermal.current()
        let directory = FileManager.default.temporaryDirectory
        let chunkCount = max(1, (sizeMB * 1_048_576) / chunkBytes)
        let totalBytes = chunkCount * chunkBytes
        let freeBytes = availableBytes(at: directory)
        let requiredBytes = UInt64(totalBytes) * 3
        guard let available = freeBytes, available >= requiredBytes else {
            throw BenchmarkError.insufficientDiskSpace(requiredBytes: requiredBytes, availableBytes: freeBytes ?? 0)
        }

        let path = directory.appendingPathComponent("MacInspectPro-bench-\(UUID().uuidString)").path
        let fd = open(path, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw posixFailure("Could not create the test file") }
        defer { close(fd) }
        // Unlinking now means a crash or force-quit can never leave the file behind; the fd keeps the data alive.
        let unlinked = unlink(path) == 0
        defer { if !unlinked { _ = unlink(path) } }
        _ = fcntl(fd, F_NOCACHE, 1)

        let buffer = UnsafeMutableRawPointer.allocate(byteCount: chunkBytes, alignment: 16_384)
        defer { buffer.deallocate() }
        arc4random_buf(buffer, chunkBytes)

        let measured: DiskPass
        if kind == .diskWrite {
            measured = try writePass(fd: fd, buffer: buffer, chunkCount: chunkCount, timeLimit: context.duration,
                                     context: context, progressRange: 0...1)
        } else {
            let prepared = try writePass(fd: fd, buffer: buffer, chunkCount: chunkCount, timeLimit: context.duration,
                                         context: context, progressRange: 0...0.3)
            guard lseek(fd, 0, SEEK_SET) == 0 else { throw posixFailure("Could not rewind the test file") }
            measured = try readPass(fd: fd, buffer: buffer, expectedBytes: prepared.bytes, context: context,
                                    progressRange: 0.3...1)
        }

        let megabytesPerSecond = measured.elapsed > 0 ? Double(measured.bytes) / measured.elapsed / 1e6 : 0
        let freeText = ByteCountFormatter.string(fromByteCount: Int64(clamping: available), countStyle: .file)
        context.report(1)
        return BenchmarkResult(
            kind: kind, value: megabytesPerSecond, unit: "MB/s", durationSeconds: measured.elapsed,
            samples: measured.samples.map { $0 / 1e6 }, thermalStart: thermalStart, thermalEnd: BenchThermal.current(),
            notes: [
                "\(kind == .diskWrite ? "Wrote" : "Read") \(measured.bytes / 1_048_576) MB sequentially in 8 MB chunks with caching disabled (F_NOCACHE).",
                "Free space before the test: \(freeText). Very low free space can reduce SSD speed.",
                "Measured through the file system; FileVault encryption is included in the result when enabled.",
                "Temporary test file was unlinked as soon as it was created and released after the run (1 MB = 10^6 bytes)."
            ]
        )
    }

    struct DiskPass {
        var bytes: Int
        var elapsed: Double
        var samples: [Double]
    }

    private static func writePass(
        fd: Int32, buffer: UnsafeMutableRawPointer, chunkCount: Int, timeLimit: Double,
        context: BenchContext, progressRange: ClosedRange<Double>
    ) throws -> DiskPass {
        var recorder = BenchRecorder()
        var written = 0
        for chunk in 0..<chunkCount {
            try context.checkCancelled()
            buffer.storeBytes(of: UInt64(chunk), as: UInt64.self)
            try writeFully(fd: fd, buffer: UnsafeRawPointer(buffer), count: chunkBytes)
            written += chunkBytes
            let now = BenchClock.now()
            recorder.update(totalUnits: Double(written), now: now)
            let fraction = max(Double(chunk + 1) / Double(chunkCount), recorder.elapsed(at: now) / timeLimit)
            context.report(progressRange.lowerBound + (progressRange.upperBound - progressRange.lowerBound) * min(fraction, 1))
            if recorder.elapsed(at: now) >= timeLimit || context.shouldStopForThermal() { break }
        }
        guard fsync(fd) == 0 else { throw posixFailure("Could not flush the test file") }
        let end = BenchClock.now()
        recorder.finish(totalUnits: Double(written), now: end)
        return DiskPass(bytes: written, elapsed: recorder.elapsed(at: end), samples: recorder.samples)
    }

    private static func readPass(
        fd: Int32, buffer: UnsafeMutableRawPointer, expectedBytes: Int,
        context: BenchContext, progressRange: ClosedRange<Double>
    ) throws -> DiskPass {
        var recorder = BenchRecorder()
        var total = 0
        while total < expectedBytes {
            try context.checkCancelled()
            let count = Darwin.read(fd, buffer, chunkBytes)
            if count < 0 {
                if errno == EINTR { continue }
                throw posixFailure("Could not read the test file")
            }
            if count == 0 { break }
            total += count
            let now = BenchClock.now()
            recorder.update(totalUnits: Double(total), now: now)
            let fraction = max(Double(total) / Double(max(expectedBytes, 1)), recorder.elapsed(at: now) / context.duration)
            context.report(progressRange.lowerBound + (progressRange.upperBound - progressRange.lowerBound) * min(fraction, 1))
            if recorder.elapsed(at: now) >= context.duration || context.shouldStopForThermal() { break }
        }
        let end = BenchClock.now()
        recorder.finish(totalUnits: Double(total), now: end)
        return DiskPass(bytes: total, elapsed: recorder.elapsed(at: end), samples: recorder.samples)
    }

    private static func writeFully(fd: Int32, buffer: UnsafeRawPointer, count: Int) throws {
        var offset = 0
        while offset < count {
            let result = Darwin.write(fd, buffer.advanced(by: offset), count - offset)
            if result < 0 {
                if errno == EINTR { continue }
                throw posixFailure("Could not write the test file")
            }
            offset += result
        }
    }

    static func availableBytes(at url: URL) -> UInt64? {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        if let values = try? url.resourceValues(forKeys: keys) {
            if let important = values.volumeAvailableCapacityForImportantUsage, important > 0 { return UInt64(important) }
            if let plain = values.volumeAvailableCapacity, plain > 0 { return UInt64(plain) }
        }
        let attributes = try? FileManager.default.attributesOfFileSystem(forPath: url.path)
        return (attributes?[.systemFreeSize] as? NSNumber)?.uint64Value
    }

    private static func posixFailure(_ message: String) -> BenchmarkError {
        .failed("\(message): \(String(cString: strerror(errno)))")
    }
}
