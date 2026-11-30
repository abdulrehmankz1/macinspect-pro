import Foundation

/// A complete simulated inspection: snapshot, benchmark results and manual outcomes. Everything is marked SIMULATED DATA.
public struct DemoProfile: Identifiable, Sendable, Hashable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let snapshot: SystemSnapshot
    public let benchmarks: [BenchmarkResult]
    public let manualResults: [CheckResult]

    public init(
        id: String, title: String, subtitle: String, snapshot: SystemSnapshot,
        benchmarks: [BenchmarkResult], manualResults: [CheckResult]
    ) {
        self.id = id; self.title = title; self.subtitle = subtitle
        self.snapshot = snapshot; self.benchmarks = benchmarks; self.manualResults = manualResults
    }

    public func benchmark(for kind: BenchmarkKind) -> BenchmarkResult? {
        benchmarks.first { $0.kind == kind }
    }
}

/// Serves a demo profile's snapshot with a short artificial delay so the collection UI can be demonstrated.
public struct DemoSnapshotProvider: SnapshotProvider {
    public let profile: DemoProfile
    public var isSimulated: Bool { true }

    public init(profile: DemoProfile) {
        self.profile = profile
    }

    public func collect(progress: @escaping @Sendable (String) -> Void) async -> SystemSnapshot {
        let steps = [
            "Reading hardware configuration", "Reading battery health", "Reading storage and SMART status",
            "Reading displays", "Reading Wi-Fi and Bluetooth", "Reading ports and thermal sensors",
            "Reading security and management state", "Enumerating audio and camera devices"
        ]
        for step in steps {
            progress("[Simulated] \(step)…")
            try? await Task.sleep(nanoseconds: 120_000_000)
        }
        progress("[Simulated] Collection complete")
        var snapshot = profile.snapshot
        snapshot.isSimulated = true
        snapshot.collectedAt = Date()
        if !snapshot.collectionErrors.contains(where: { $0.contains("SIMULATED DATA") }) {
            snapshot.collectionErrors.insert(DemoProfiles.simulatedNotice, at: 0)
        }
        return snapshot
    }
}

/// Replays a demo profile's benchmark result after a short simulated progress animation (under 2 s).
public struct DemoBenchmarkRunner: BenchmarkRunning {
    public let profile: DemoProfile
    public var isSimulated: Bool { true }

    public init(profile: DemoProfile) {
        self.profile = profile
    }

    public func run(
        _ kind: BenchmarkKind,
        configuration: BenchmarkConfiguration,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> BenchmarkResult {
        let steps = 15
        for step in 0...steps {
            if Task.isCancelled { throw BenchmarkError.cancelled }
            progress(Double(step) / Double(steps))
            if step < steps { try? await Task.sleep(nanoseconds: 80_000_000) }
        }
        if Task.isCancelled { throw BenchmarkError.cancelled }
        guard var result = profile.benchmark(for: kind) else {
            throw BenchmarkError.unsupported("No simulated \(kind.title) result in this demo profile")
        }
        result.isSimulated = true
        result.timestamp = Date()
        if !result.notes.contains("SIMULATED DATA") { result.notes.insert("SIMULATED DATA", at: 0) }
        return result
    }
}
