import AppKit
import Foundation
import UniformTypeIdentifiers
import MacInspectKit

/// Single source of truth for the inspection session, settings and navigation.
@MainActor
final class InspectionStore: ObservableObject {
    // MARK: Inspection data

    @Published private(set) var snapshot: SystemSnapshot?
    @Published private(set) var modelSpec: MacModelSpec?
    @Published private(set) var results: [String: CheckResult]
    @Published private(set) var benchmarks: [BenchmarkKind: BenchmarkResult]
    @Published private(set) var inspectionDate: Date?
    @Published private(set) var lastExportDate: Date?

    // MARK: Mode & settings

    /// Switching modes clears the session so real and simulated data never mix.
    @Published var isDemoMode: Bool {
        didSet {
            guard oldValue != isDemoMode else { return }
            defaults.set(isDemoMode, forKey: Keys.demoMode)
            resetSession()
        }
    }

    @Published var selectedDemoProfileID: String {
        didSet {
            guard oldValue != selectedDemoProfileID else { return }
            defaults.set(selectedDemoProfileID, forKey: Keys.demoProfile)
            if isDemoMode { resetSession() }
        }
    }

    @Published var serialPrivacy: SerialPrivacy {
        didSet { defaults.set(serialPrivacy.rawValue, forKey: Keys.serialPrivacy) }
    }

    /// Session-only: the buyer's name is never stored on the inspected (seller's) Mac.
    @Published var inspectorName: String = ""

    @Published var benchmarkDurationSeconds: Double {
        didSet { defaults.set(benchmarkDurationSeconds, forKey: Keys.benchmarkDuration) }
    }

    @Published var diskTestSizeMB: Int {
        didSet { defaults.set(diskTestSizeMB, forKey: Keys.diskTestSize) }
    }

    /// Opt-in: runs a user-installed smartctl (third-party, user-writable location) during live scans.
    @Published var allowThirdPartySmartctl: Bool {
        didSet { defaults.set(allowThirdPartySmartctl, forKey: Keys.allowSmartctl) }
    }

    // MARK: Activity

    @Published private(set) var isCollecting = false
    @Published private(set) var collectionLog: [String] = []
    @Published private(set) var isBenchmarking = false
    /// True while "Start Test" runs diagnostics, then benchmarks, then opens the hands-on tests.
    @Published private(set) var isRunningStartTest = false
    /// Session-only choice on the start screen; benchmarks stay user-started through this explicit opt-in.
    @Published var startTestIncludesBenchmarks = true
    @Published private(set) var runningBenchmark: BenchmarkKind?
    @Published private(set) var queuedBenchmarks: [BenchmarkKind] = []
    @Published private(set) var benchmarkProgress: Double = 0
    @Published private(set) var benchmarkErrors: [BenchmarkKind: String] = [:]
    @Published var isShowingAlert = false
    @Published private(set) var alertMessage = ""

    // MARK: Navigation

    @Published var selection: SidebarItem? = .dashboard
    @Published var guidedStep: GuidedStep = .detect
    @Published private(set) var skippedGuidedSteps: Set<GuidedStep>

    static let diskSizeOptionsMB = [128, 256, 512, 1024, 2048]

    private let defaults = UserDefaults.standard
    private let persistence = SessionPersistence()
    private var sessionToken = UUID()
    private var collectionTask: Task<Void, Never>?
    private var benchmarkTask: Task<Void, Never>?
    private var sharingPicker: NSSharingServicePicker?

    private enum Keys {
        static let demoMode = "demoMode"
        static let demoProfile = "demoProfileID"
        static let serialPrivacy = "serialPrivacy"
        static let inspectorName = "inspectorName"
        static let benchmarkDuration = "benchmarkDurationSeconds"
        static let diskTestSize = "diskTestSizeMB"
        static let allowSmartctl = "allowThirdPartySmartctl"
    }

    init() {
        let defaults = UserDefaults.standard
        let session = SessionPersistence().load()
        let range = BenchmarkConfiguration.allowedDuration
        let storedDuration = defaults.object(forKey: Keys.benchmarkDuration) as? Double ?? 8
        let storedDiskSize = defaults.object(forKey: Keys.diskTestSize) as? Int ?? 512
        let storedProfile = session?.demoProfileID ?? defaults.string(forKey: Keys.demoProfile)

        _isDemoMode = Published(initialValue: session?.isDemoMode ?? defaults.bool(forKey: Keys.demoMode))
        _selectedDemoProfileID = Published(initialValue: storedProfile ?? DemoProfiles.all.first?.id ?? "")
        _serialPrivacy = Published(initialValue: defaults.string(forKey: Keys.serialPrivacy).flatMap(SerialPrivacy.init(rawValue:)) ?? .masked)
        defaults.removeObject(forKey: Keys.inspectorName)
        _benchmarkDurationSeconds = Published(initialValue: min(max(storedDuration, range.lowerBound), range.upperBound))
        _allowThirdPartySmartctl = Published(initialValue: defaults.bool(forKey: Keys.allowSmartctl))
        _diskTestSizeMB = Published(initialValue: Self.diskSizeOptionsMB.contains(storedDiskSize) ? storedDiskSize : 512)
        // Inspection data is never restored across launches: a saved file on the inspected Mac could be forged.
        _snapshot = Published(initialValue: nil)
        _modelSpec = Published(initialValue: nil)
        _results = Published(initialValue: [:])
        _benchmarks = Published(initialValue: [:])
        _inspectionDate = Published(initialValue: nil)
        _lastExportDate = Published(initialValue: nil)
        _skippedGuidedSteps = Published(initialValue: Set(session?.skippedGuidedSteps ?? []))
        Self.purgeSharedReports()
    }

    // MARK: Demo profiles

    var demoProfiles: [DemoProfile] { DemoProfiles.all }

    var selectedDemoProfile: DemoProfile? {
        DemoProfiles.all.first { $0.id == selectedDemoProfileID } ?? DemoProfiles.all.first
    }

    // MARK: Start Test

    /// One-click flow: automatic diagnostics, optional benchmarks, then the guided hands-on tests.
    func startTest() {
        guard !isCollecting, !isBenchmarking else { return }
        isRunningStartTest = true
        runAutomaticDiagnostics()
        if !isCollecting { isRunningStartTest = false }
    }

    private func continueStartTestAfterCollection() {
        guard isRunningStartTest else { return }
        // Demo profiles already carry simulated benchmark results.
        if startTestIncludesBenchmarks && !isDemoMode {
            runAllBenchmarks()
            if !isBenchmarking { completeStartTest() }
        } else {
            completeStartTest()
        }
    }

    private func completeStartTest() {
        guard isRunningStartTest else { return }
        isRunningStartTest = false
        guidedStep = .physicalTests
        selection = .guided
    }

    // MARK: Automatic diagnostics

    func runAutomaticDiagnostics() {
        guard !isCollecting, !isBenchmarking else { return }
        let provider: any SnapshotProvider
        if isDemoMode {
            guard let profile = selectedDemoProfile else { return presentAlert("No demo profile is available.") }
            provider = DemoSnapshotProvider(profile: profile)
        } else {
            provider = LiveSnapshotProvider(allowThirdPartySmartctl: allowThirdPartySmartctl)
        }
        let token = sessionToken
        isCollecting = true
        collectionLog = [isDemoMode ? "Loading simulated demo profile…" : "Starting local diagnostics…"]
        collectionTask = Task {
            let collected = await Self.collect(using: provider) { message in
                Task { @MainActor in self.appendLog(message, token: token) }
            }
            self.finishCollection(collected, token: token)
        }
    }

    nonisolated private static func collect(
        using provider: any SnapshotProvider,
        progress: @escaping @Sendable (String) -> Void
    ) async -> SystemSnapshot {
        await provider.collect(progress: progress)
    }

    private func appendLog(_ message: String, token: UUID) {
        guard token == sessionToken, isCollecting else { return }
        collectionLog.append(message)
    }

    private func finishCollection(_ collected: SystemSnapshot, token: UUID) {
        guard token == sessionToken else { return }
        let spec = MacCatalog.spec(for: collected.hardware)
        var merged = results.filter { $0.value.source == .manual }
        for result in DiagnosticEvaluator.evaluate(collected, spec: spec) {
            merged[result.id] = result
        }
        if isDemoMode, let profile = selectedDemoProfile {
            for benchmark in profile.benchmarks where benchmarks[benchmark.kind] == nil {
                var simulated = benchmark
                simulated.isSimulated = true
                benchmarks[benchmark.kind] = simulated
            }
            for manual in profile.manualResults where merged[manual.id] == nil {
                var simulated = manual
                simulated.isSimulated = true
                merged[manual.id] = simulated
            }
        }
        snapshot = collected
        modelSpec = spec
        results = merged
        rebuildBenchmarkResults()
        inspectionDate = Date()
        isCollecting = false
        collectionLog.append("Diagnostics complete.")
        persist()
        continueStartTestAfterCollection()
    }

    // MARK: Benchmarks

    var benchmarkConfiguration: BenchmarkConfiguration {
        BenchmarkConfiguration(durationSeconds: benchmarkDurationSeconds, diskTestSizeMB: diskTestSizeMB)
    }

    func runBenchmark(_ kind: BenchmarkKind) {
        startBenchmarks([kind])
    }

    func runAllBenchmarks() {
        startBenchmarks(BenchmarkKind.allCases)
    }

    func cancelBenchmarks() {
        benchmarkTask?.cancel()
    }

    private func startBenchmarks(_ kinds: [BenchmarkKind]) {
        guard !isBenchmarking, !isCollecting, !kinds.isEmpty else { return }
        let runner: any BenchmarkRunning
        if isDemoMode {
            guard let profile = selectedDemoProfile else { return presentAlert("No demo profile is available.") }
            runner = DemoBenchmarkRunner(profile: profile)
        } else {
            runner = LiveBenchmarkRunner()
        }
        let configuration = benchmarkConfiguration
        let token = sessionToken
        isBenchmarking = true
        queuedBenchmarks = kinds
        benchmarkTask = Task {
            for kind in kinds {
                guard !Task.isCancelled, token == self.sessionToken else { break }
                self.beginBenchmark(kind)
                do {
                    let result = try await Self.execute(kind, runner: runner, configuration: configuration) { fraction in
                        Task { @MainActor in self.updateBenchmarkProgress(fraction, kind: kind, token: token) }
                    }
                    self.storeBenchmark(result, token: token)
                } catch {
                    if Self.isCancellation(error) || Task.isCancelled { break }
                    self.recordBenchmarkError(error, kind: kind, token: token)
                }
            }
            self.finishBenchmarks(token: token)
        }
    }

    nonisolated private static func execute(
        _ kind: BenchmarkKind,
        runner: any BenchmarkRunning,
        configuration: BenchmarkConfiguration,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> BenchmarkResult {
        try await runner.run(kind, configuration: configuration, progress: progress)
    }

    nonisolated private static func isCancellation(_ error: any Error) -> Bool {
        if error is CancellationError { return true }
        if case .cancelled? = error as? BenchmarkError { return true }
        return false
    }

    private func beginBenchmark(_ kind: BenchmarkKind) {
        runningBenchmark = kind
        benchmarkProgress = 0
        benchmarkErrors[kind] = nil
    }

    private func updateBenchmarkProgress(_ fraction: Double, kind: BenchmarkKind, token: UUID) {
        guard token == sessionToken, runningBenchmark == kind else { return }
        benchmarkProgress = min(max(fraction, 0), 1)
    }

    private func storeBenchmark(_ result: BenchmarkResult, token: UUID) {
        guard token == sessionToken else { return }
        benchmarks[result.kind] = result
        queuedBenchmarks.removeAll { $0 == result.kind }
        rebuildBenchmarkResults()
        persist()
    }

    private func recordBenchmarkError(_ error: any Error, kind: BenchmarkKind, token: UUID) {
        guard token == sessionToken else { return }
        benchmarkErrors[kind] = error.localizedDescription
        queuedBenchmarks.removeAll { $0 == kind }
    }

    private func finishBenchmarks(token: UUID) {
        guard token == sessionToken else { return }
        isBenchmarking = false
        runningBenchmark = nil
        queuedBenchmarks = []
        benchmarkProgress = 0
        benchmarkTask = nil
        completeStartTest()
    }

    /// Re-evaluates benchmark results and replaces previous benchmark-derived checks.
    private func rebuildBenchmarkResults() {
        var merged = results.filter { $0.value.source != .benchmark }
        if !benchmarks.isEmpty {
            let hardware = snapshot?.hardware ?? (isDemoMode ? selectedDemoProfile?.snapshot.hardware : nil) ?? HardwareInfo()
            let ordered = BenchmarkKind.allCases.compactMap { benchmarks[$0] }
            for result in BenchmarkEvaluator.evaluate(ordered, hardware: hardware, spec: modelSpec) {
                merged[result.id] = result
            }
        }
        results = merged
    }

    // MARK: Manual tests

    /// Records an inspector verdict; `.notTested` acts as "skip" and keeps the test revisitable.
    func recordManual(_ test: ManualTestID, status: TestStatus, notes: String? = nil, evidence: [Evidence] = []) {
        results[test.resultID] = ManualResultFactory.make(test, status: status, notes: notes, evidence: evidence, isSimulated: isDemoMode)
        persist()
    }

    func result(for test: ManualTestID) -> CheckResult? {
        results[test.resultID]
    }

    var applicableManualTests: [ManualTestID] {
        ManualTestID.allCases.filter { $0.applies(to: modelSpec) }
    }

    // MARK: Assessment & report

    var orderedResults: [CheckResult] {
        let areaOrder = Dictionary(uniqueKeysWithValues: InspectionArea.allCases.enumerated().map { ($1, $0) })
        return results.values.sorted {
            let lhs = areaOrder[$0.area] ?? 0, rhs = areaOrder[$1.area] ?? 0
            return lhs == rhs ? $0.id < $1.id : lhs < rhs
        }
    }

    var orderedBenchmarks: [BenchmarkResult] {
        BenchmarkKind.allCases.compactMap { benchmarks[$0] }
    }

    var assessment: PurchaseAssessment {
        PurchaseDecisionEngine.assess(results: assessedResults, applicableManualTests: applicableManualTests, isSimulated: isDemoMode)
    }

    /// Benchmarks never run still count as NOT TESTED, so skipping them lowers the score, coverage and grade.
    private var assessedResults: [CheckResult] {
        guard let snapshot, !results.values.contains(where: { $0.source == .benchmark }) else { return orderedResults }
        return orderedResults + BenchmarkEvaluator.evaluate([], hardware: snapshot.hardware, spec: modelSpec)
    }

    var canExport: Bool { snapshot != nil && !isCollecting }

    func makeReport() -> InspectionReport {
        let name = inspectorName.trimmingCharacters(in: .whitespacesAndNewlines)
        return InspectionReport(
            snapshot: snapshot ?? SystemSnapshot(isSimulated: isDemoMode),
            modelSpec: modelSpec,
            results: orderedResults,
            benchmarks: orderedBenchmarks,
            assessment: assessment,
            inspectionDate: inspectionDate ?? Date(),
            inspectorName: name.isEmpty ? nil : name,
            serialPrivacy: serialPrivacy,
            appVersion: Self.appVersion
        )
    }

    /// Asks for a destination and writes the PDF report there.
    func exportPDF() {
        guard canExport else { return }
        let panel = NSSavePanel()
        panel.title = "Export Inspection Report"
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = suggestedFileName
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try PDFReportGenerator.makePDF(makeReport())
            try data.write(to: url, options: .atomic)
            lastExportDate = Date()
            persist()
        } catch {
            presentAlert("The report could not be saved. \(error.localizedDescription)")
        }
    }

    /// Writes the PDF to a temporary file and opens the system share picker anchored to `anchor`.
    func shareReport(from anchor: NSView?) {
        guard canExport else { return }
        guard let view = anchor ?? NSApp.keyWindow?.contentView else { return }
        do {
            let data = try PDFReportGenerator.makePDF(makeReport())
            let folder = Self.shareDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let url = folder.appendingPathComponent(suggestedFileName)
            try data.write(to: url, options: .atomic)
            let picker = NSSharingServicePicker(items: [url])
            sharingPicker = picker
            picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
            lastExportDate = Date()
            persist()
        } catch {
            presentAlert("The report could not be prepared for sharing. \(error.localizedDescription)")
        }
    }

    private static let shareDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("MacInspectProShare", isDirectory: true)

    /// Removes PDFs left over from earlier share sessions.
    static func purgeSharedReports() {
        try? FileManager.default.removeItem(at: shareDirectory)
    }

    private var suggestedFileName: String {
        let date = (inspectionDate ?? Date()).formatted(.iso8601.year().month().day())
        let suffix = isDemoMode ? " (SIMULATED)" : ""
        return "MacInspect Report \(date)\(suffix).pdf"
    }

    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    // MARK: Guided workflow

    func skipGuidedStep(_ step: GuidedStep) {
        skippedGuidedSteps.insert(step)
        if let next = step.next { guidedStep = next }
        persist()
    }

    func openGuidedStep(_ step: GuidedStep) {
        skippedGuidedSteps.remove(step)
        guidedStep = step
        selection = .guided
    }

    // MARK: Session lifecycle

    /// Clears all results, benchmarks and the saved session; settings are kept.
    func resetSession() {
        collectionTask?.cancel()
        benchmarkTask?.cancel()
        collectionTask = nil
        benchmarkTask = nil
        sessionToken = UUID()
        snapshot = nil
        modelSpec = nil
        results = [:]
        benchmarks = [:]
        inspectionDate = nil
        lastExportDate = nil
        isCollecting = false
        collectionLog = []
        isBenchmarking = false
        runningBenchmark = nil
        queuedBenchmarks = []
        benchmarkProgress = 0
        benchmarkErrors = [:]
        isRunningStartTest = false
        skippedGuidedSteps = []
        inspectorName = ""
        guidedStep = .detect
        persist()
    }

    private func persist() {
        let session = PersistedSession(
            isDemoMode: isDemoMode,
            demoProfileID: selectedDemoProfileID,
            snapshot: nil,
            modelSpec: nil,
            results: [],
            benchmarks: [],
            inspectionDate: nil,
            lastExportDate: nil,
            skippedGuidedSteps: skippedGuidedSteps.sorted { $0.rawValue < $1.rawValue }
        )
        do {
            try persistence.save(session)
        } catch {
            presentAlert("The session could not be saved locally. \(error.localizedDescription)")
        }
    }

    private func presentAlert(_ message: String) {
        alertMessage = message
        isShowingAlert = true
    }
}
