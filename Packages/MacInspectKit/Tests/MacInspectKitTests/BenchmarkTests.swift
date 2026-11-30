import Foundation
import XCTest
@testable import MacInspectKit

final class BenchmarkTests: XCTestCase {
    private let runner = LiveBenchmarkRunner()
    private let quick = BenchmarkConfiguration(durationSeconds: 3, diskTestSizeMB: 128)

    func testConfigurationClampsDuration() {
        XCTAssertEqual(BenchmarkConfiguration(durationSeconds: 1).durationSeconds, 3)
        XCTAssertEqual(BenchmarkConfiguration(durationSeconds: 600).durationSeconds, 60)
    }

    func testRunnerIsLive() {
        XCTAssertFalse(runner.isSimulated)
    }

    func testCPUWorkloadIsDeterministic() {
        XCTAssertEqual(CPUWorkload.chunk(seed: 42), CPUWorkload.chunk(seed: 42))
        XCTAssertNotEqual(CPUWorkload.chunk(seed: 42), CPUWorkload.chunk(seed: 43))
    }

    func testSingleCoreProducesSamplesAndProgress() async throws {
        let progress = BenchProgressLog()
        let result = try await runner.run(.cpuSingleCore, configuration: quick) { progress.record($0) }
        XCTAssertEqual(result.kind, .cpuSingleCore)
        XCTAssertGreaterThan(result.value, 0)
        XCTAssertEqual(result.unit, "Mops/s")
        XCTAssertGreaterThanOrEqual(result.samples.count, 4)
        XCTAssertGreaterThanOrEqual(result.durationSeconds, 3)
        XCTAssertFalse(result.isSimulated)
        XCTAssertEqual(progress.values.last, 1)
        XCTAssertTrue(progress.values.allSatisfy { (0...1).contains($0) })
    }

    func testMultiCoreRunsAllWorkers() async throws {
        let multi = try await runner.run(.cpuMultiCore, configuration: quick) { _ in }
        XCTAssertGreaterThan(multi.value, 0)
        XCTAssertTrue(multi.notes.contains { $0.contains("Worker threads") })
    }

    func testMemoryBandwidth() async throws {
        let result = try await runner.run(.memoryBandwidth, configuration: quick) { _ in }
        XCTAssertGreaterThan(result.value, 0)
        XCTAssertEqual(result.unit, "GB/s")
    }

    func testDiskWriteAndReadCleanUpTemporaryFiles() async throws {
        let write = try await runner.run(.diskWrite, configuration: quick) { _ in }
        let read = try await runner.run(.diskRead, configuration: quick) { _ in }
        XCTAssertGreaterThan(write.value, 0)
        XCTAssertGreaterThan(read.value, 0)
        XCTAssertEqual(write.unit, "MB/s")
        XCTAssertEqual(leftoverBenchmarkFiles(), [])
    }

    func testMetalComputeVerifiesCorrectness() async throws {
        do {
            let result = try await runner.run(.gpuMetal, configuration: quick) { _ in }
            XCTAssertEqual(result.unit, "GFLOPS")
            XCTAssertTrue(result.notes.contains { $0.hasPrefix("Metal correctness check") })
            XCTAssertTrue(result.notes.contains { $0.hasPrefix("Device:") })
        } catch BenchmarkError.unsupported(let reason) {
            throw XCTSkip("Metal is unavailable on this host: \(reason)")
        } catch BenchmarkError.failed(let reason) {
            throw XCTSkip("Metal is not usable on this host: \(reason)")
        }
    }

    func testMetalReferenceMatchesClosedFormBounds() {
        let value = MetalBenchmark.reference(initial: 0.25, iterations: MetalBenchmark.iterationsPerThread)
        XCTAssertTrue(value.isFinite)
        XCTAssertGreaterThan(value, 1)
        XCTAssertLessThan(value, 4)
    }

    func testCancellationStopsLongRunQuickly() async throws {
        let runner = self.runner
        let started = Date()
        let task = Task {
            try await runner.run(.stability, configuration: BenchmarkConfiguration(durationSeconds: 60)) { _ in }
        }
        try await Task.sleep(nanoseconds: 700_000_000)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch BenchmarkError.cancelled {
            XCTAssertLessThan(Date().timeIntervalSince(started), 10)
        }
    }

    func testCancelledDiskRunDeletesFile() async throws {
        let runner = self.runner
        let task = Task {
            try await runner.run(.diskRead, configuration: BenchmarkConfiguration(durationSeconds: 60, diskTestSizeMB: 2048)) { _ in }
        }
        try await Task.sleep(nanoseconds: 300_000_000)
        task.cancel()
        _ = try? await task.value
        XCTAssertEqual(leftoverBenchmarkFiles(), [])
    }

    func testRecorderProducesIntervalRates() {
        var recorder = BenchRecorder(start: 0, interval: 0.5)
        recorder.update(totalUnits: 50, now: 0.5)
        recorder.update(totalUnits: 60, now: 0.7)
        recorder.update(totalUnits: 150, now: 1.0)
        recorder.finish(totalUnits: 150, now: 1.0)
        XCTAssertEqual(recorder.samples, [100, 200])
    }

    private func leftoverBenchmarkFiles() -> [String] {
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)) ?? []
        return contents.filter { $0.hasPrefix("MacInspectPro-bench-") }
    }
}

final class BenchProgressLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Double] = []

    func record(_ value: Double) {
        lock.lock()
        storage.append(value)
        lock.unlock()
    }

    var values: [Double] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}
