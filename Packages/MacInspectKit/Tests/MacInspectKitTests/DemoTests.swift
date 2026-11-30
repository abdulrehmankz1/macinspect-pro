import Foundation
import XCTest
@testable import MacInspectKit

final class DemoTests: XCTestCase {
    func testSevenProfilesWithExpectedModels() {
        let identifiers = DemoProfiles.all.compactMap { $0.snapshot.hardware.modelIdentifier }
        XCTAssertEqual(identifiers, [
            "MacBookPro14,2", "MacBookPro16,1", "MacBookPro17,1", "MacBookPro18,3", "MacBookPro18,2", "Mac14,9", "Mac15,6"
        ])
        XCTAssertEqual(Set(DemoProfiles.all.map(\.id)).count, 7)
    }

    func testEverythingIsMarkedSimulated() {
        for profile in DemoProfiles.all {
            XCTAssertTrue(profile.snapshot.isSimulated, profile.id)
            XCTAssertTrue(profile.snapshot.collectionErrors.contains { $0.contains("SIMULATED DATA") }, profile.id)
            XCTAssertTrue(profile.snapshot.hardware.serialNumber?.hasPrefix("DEMO") == true, profile.id)
            XCTAssertEqual(Set(profile.benchmarks.map(\.kind)), Set(BenchmarkKind.allCases), profile.id)
            for benchmark in profile.benchmarks {
                XCTAssertTrue(benchmark.isSimulated, profile.id)
                XCTAssertTrue(benchmark.notes.contains("SIMULATED DATA"), profile.id)
                XCTAssertGreaterThan(benchmark.value, 0, profile.id)
            }
            XCTAssertFalse(profile.manualResults.isEmpty, profile.id)
            for result in profile.manualResults {
                XCTAssertTrue(result.isSimulated, profile.id)
                XCTAssertEqual(result.source, .manual, profile.id)
            }
        }
    }

    func testScenarioConditionsCoverRecommendationPaths() throws {
        let intel2017 = try XCTUnwrap(DemoProfiles.profile(id: "demo.mbp13-2017"))
        XCTAssertEqual(intel2017.snapshot.battery.cycleCount, 1040)
        XCTAssertEqual(intel2017.snapshot.battery.condition, "Service Recommended")
        XCTAssertEqual(intel2017.manualResults.first(where: { $0.id == ManualTestID.keyboardKeys.resultID })?.status, .fail)

        let m1Max = try XCTUnwrap(DemoProfiles.profile(id: "demo.mbp16-m1max"))
        XCTAssertEqual(m1Max.snapshot.security.mdmEnrolled, true)
        XCTAssertEqual(m1Max.snapshot.security.depEnrolled, true)

        let m1Pro = try XCTUnwrap(DemoProfiles.profile(id: "demo.mbp14-m1pro"))
        XCTAssertNil(m1Pro.snapshot.security.activationLockEnabled)
        XCTAssertLessThan(m1Pro.manualResults.count, ManualTestID.allCases.count)

        let m2Pro = try XCTUnwrap(DemoProfiles.profile(id: "demo.mbp14-m2pro"))
        XCTAssertEqual(m2Pro.manualResults.count, ManualTestID.allCases.count)
        XCTAssertTrue(m2Pro.manualResults.allSatisfy { $0.status == .pass })

        let m3Pro = try XCTUnwrap(DemoProfiles.profile(id: "demo.mbp14-m3pro"))
        XCTAssertEqual(m3Pro.snapshot.security.activationLockEnabled, true)

        let gpuNotes = DemoProfiles.all.flatMap { $0.benchmark(for: .gpuMetal)?.notes ?? [] }
        XCTAssertTrue(gpuNotes.contains("Metal correctness check passed"))
    }

    func testUnreadableActivationLockNeedsVerification() throws {
        let m1Pro = try XCTUnwrap(DemoProfiles.profile(id: "demo.mbp14-m1pro"))
        let spec = MacCatalog.spec(for: m1Pro.snapshot.hardware)
        let results = DiagnosticEvaluator.evaluate(m1Pro.snapshot, spec: spec) + m1Pro.manualResults
        let lock = try XCTUnwrap(results.first { $0.id == "security.activationLock" })
        XCTAssertNotEqual(lock.status, .pass)
        XCTAssertFalse(lock.status.isCompleted)
        let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: ManualTestID.allCases, isSimulated: true)
        XCTAssertEqual(assessment.recommendation, .buyAfterVerification)
        XCTAssertFalse(assessment.securityVerified)
        XCTAssertTrue(assessment.criticalIssues.contains { $0.id == "security.activationLock" })
    }

    func testSnapshotProviderReportsSimulatedProgress() async {
        let profile = DemoProfiles.all[0]
        let provider = DemoSnapshotProvider(profile: profile)
        let log = DemoMessageLog()
        let snapshot = await provider.collect { log.record($0) }
        XCTAssertTrue(provider.isSimulated)
        XCTAssertTrue(snapshot.isSimulated)
        XCTAssertEqual(snapshot.hardware, profile.snapshot.hardware)
        XCTAssertFalse(log.messages.isEmpty)
        XCTAssertTrue(log.messages.allSatisfy { $0.hasPrefix("[Simulated] ") })
    }

    func testBenchmarkRunnerReplaysProfileQuickly() async throws {
        let profile = DemoProfiles.all[3]
        let runner = DemoBenchmarkRunner(profile: profile)
        let started = Date()
        let result = try await runner.run(.gpuMetal, configuration: BenchmarkConfiguration()) { _ in }
        XCTAssertLessThanOrEqual(Date().timeIntervalSince(started), 2.5)
        XCTAssertTrue(runner.isSimulated)
        XCTAssertTrue(result.isSimulated)
        XCTAssertEqual(result.value, profile.benchmark(for: .gpuMetal)?.value)
        XCTAssertTrue(result.notes.contains("SIMULATED DATA"))
    }
}

final class DemoMessageLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []

    func record(_ message: String) {
        lock.lock()
        storage.append(message)
        lock.unlock()
    }

    var messages: [String] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

extension DemoTests {
    /// Runs a demo profile through the same evaluators and engine the app uses.
    static func assess(_ profile: DemoProfile) -> PurchaseAssessment {
        let spec = MacCatalog.spec(for: profile.snapshot.hardware)
        let results = DiagnosticEvaluator.evaluate(profile.snapshot, spec: spec)
            + BenchmarkEvaluator.evaluate(profile.benchmarks, hardware: profile.snapshot.hardware, spec: spec)
            + profile.manualResults
        let applicable = ManualTestID.allCases.filter { $0.applies(to: spec) }
        return PurchaseDecisionEngine.assess(results: results, applicableManualTests: applicable, isSimulated: true)
    }

    func testDemoProfilesDemonstrateSeveralGrades() throws {
        func grade(_ id: String) throws -> PurchaseAssessment { Self.assess(try XCTUnwrap(DemoProfiles.profile(id: id))) }

        let m2Pro = try grade("demo.mbp14-m2pro")
        XCTAssertEqual(m2Pro.recommendation, .goodToConsider, "\(m2Pro.rationale)")
        XCTAssertEqual(m2Pro.grade, .aPlus, "\(m2Pro.gradeCapReasons)")

        XCTAssertEqual(try grade("demo.mbp16-m1max").grade, .f)
        XCTAssertEqual(try grade("demo.mbp14-m3pro").grade, .f)

        let m1Pro = try grade("demo.mbp14-m1pro")
        XCTAssertEqual(m1Pro.grade, .incomplete)
        XCTAssertTrue(m1Pro.gradeCapReasons.contains("Ownership couldn't be confirmed."))

        XCTAssertEqual(try grade("demo.mbp13-2017").grade, .f)
        XCTAssertEqual(try grade("demo.mbp16-2019").grade, .a)
        XCTAssertEqual(try grade("demo.mbp13-m1").grade, .b)

        for profile in DemoProfiles.all {
            let assessment = Self.assess(profile)
            XCTAssertFalse(assessment.buyerVerdict.isEmpty, profile.id)
            XCTAssertTrue(assessment.gradeCapReasons.first?.hasPrefix("Based on SIMULATED demo data") ?? false, profile.id)
        }
    }
}
