import Foundation
import MacInspectKit

/// Local UI state only (mode, profile, guided progress); inspection results are never written to disk.
struct PersistedSession: Codable {
    static let currentSchema = 2

    var schemaVersion: Int = PersistedSession.currentSchema
    var isDemoMode: Bool
    var demoProfileID: String?
    var snapshot: SystemSnapshot?
    var modelSpec: MacModelSpec?
    var results: [CheckResult]
    var benchmarks: [BenchmarkResult]
    var inspectionDate: Date?
    var lastExportDate: Date?
    var skippedGuidedSteps: [GuidedStep]
}

/// Reads and writes `Application Support/MacInspect Pro/session.json`.
struct SessionPersistence {
    let fileURL: URL

    init() {
        let fileManager = FileManager.default
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        fileURL = base.appendingPathComponent("MacInspect Pro", isDirectory: true).appendingPathComponent("session.json")
    }

    func load() -> PersistedSession? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let session = try? decoder.decode(PersistedSession.self, from: data),
              session.schemaVersion == PersistedSession.currentSchema else { return nil }
        return session
    }

    func save(_ session: PersistedSession) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(session)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
