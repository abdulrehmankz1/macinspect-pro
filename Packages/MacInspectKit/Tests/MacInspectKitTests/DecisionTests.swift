import XCTest
@testable import MacInspectKit

final class PurchaseDecisionEngineTests: XCTestCase {
    private func check(_ id: String, _ area: InspectionArea, _ status: TestStatus, critical: Bool = false,
                       source: ResultSource = .automatic) -> CheckResult {
        CheckResult(id: id, area: area, title: id, status: status, summary: "\(id) is \(status.label).",
                    isCritical: critical, source: source)
    }

    /// A fully passing inspection including ownership checks and all given manual tests.
    private func cleanResults(manual: [ManualTestID] = []) -> [CheckResult] {
        [
            check("security.activationLock", .security, .pass, critical: true),
            check("security.mdm", .security, .pass, critical: true),
            check("security.dep", .security, .pass, critical: true),
            check("security.sip", .security, .pass),
            check("battery.health", .battery, .pass),
            check("storage.smart", .storage, .pass),
            check("hardware.specMatch", .hardware, .pass)
        ] + manual.map { ManualResultFactory.make($0, status: .pass) }
    }

    private func replacing(_ results: [CheckResult], with replacement: CheckResult) -> [CheckResult] {
        results.filter { $0.id != replacement.id } + [replacement]
    }

    private let manual: [ManualTestID] = [.keyboardKeys, .displayDeadPixels]

    func testAllCleanIsGoodToConsider() {
        let assessment = PurchaseDecisionEngine.assess(results: cleanResults(manual: manual), applicableManualTests: manual, isSimulated: false)
        XCTAssertEqual(assessment.recommendation, .goodToConsider)
        XCTAssertTrue(assessment.securityVerified)
        XCTAssertEqual(assessment.score, 100)
        XCTAssertTrue(assessment.outstandingChecks.isEmpty)
        XCTAssertFalse(assessment.basedOnSimulatedData)
        XCTAssertTrue(assessment.rationale.last?.contains("online Setup Assistant") ?? false)
    }

    func testCriticalFailureIsDoNotBuy() {
        for id in ["security.activationLock", "security.mdm", "security.dep"] {
            let results = replacing(cleanResults(manual: manual), with: check(id, .security, .fail, critical: true))
            let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false)
            XCTAssertEqual(assessment.recommendation, .doNotBuyYet, id)
            XCTAssertFalse(assessment.securityVerified)
            XCTAssertEqual(assessment.criticalIssues.first?.id, id)
        }
        let ssd = replacing(cleanResults(manual: manual), with: check("storage.smart", .storage, .fail, critical: true))
        XCTAssertEqual(PurchaseDecisionEngine.assess(results: ssd, applicableManualTests: manual, isSimulated: false).recommendation, .doNotBuyYet)
    }

    func testUnverifiedCriticalIsBuyAfterVerification() {
        for status in [TestStatus.notSupported, .notTested, .unknown, .warning] {
            let results = replacing(cleanResults(manual: manual), with: check("security.activationLock", .security, status, critical: true))
            let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false)
            XCTAssertEqual(assessment.recommendation, .buyAfterVerification, status.label)
            XCTAssertFalse(assessment.securityVerified)
            XCTAssertTrue(assessment.rationale.contains { $0.contains("erase") && $0.contains("Apple Account") })
        }
    }

    func testCriticalUnknownIsListedAndBlocksSecurity() {
        let results = replacing(cleanResults(manual: manual), with: check("security.activationLock", .security, .unknown, critical: true))
        let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false)
        XCTAssertEqual(assessment.recommendation, .buyAfterVerification)
        XCTAssertFalse(assessment.securityVerified)
        XCTAssertEqual(assessment.outstandingChecks, ["security.activationLock — could not be read"])
        XCTAssertTrue(assessment.rationale.contains { $0.hasPrefix("Verify: security.activationLock could not be read") })
        XCTAssertEqual(assessment.criticalIssues.map(\.id), ["security.activationLock"])
        XCTAssertTrue(assessment.failures.isEmpty)
        XCTAssertLessThan(assessment.score, 100)
    }

    func testNonCriticalUnknownNeedsVerification() throws {
        let results = replacing(cleanResults(manual: manual), with: check("battery.health", .battery, .unknown))
        let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false)
        XCTAssertEqual(assessment.recommendation, .buyAfterVerification)
        XCTAssertEqual(assessment.outstandingChecks, ["battery.health — could not be read"])
        XCTAssertTrue(assessment.failures.isEmpty)
        XCTAssertTrue(assessment.warnings.isEmpty)
        XCTAssertTrue(assessment.criticalIssues.isEmpty)
        XCTAssertTrue(assessment.securityVerified)
        XCTAssertEqual(assessment.score, 98)
        let battery = try XCTUnwrap(assessment.conditions.first { $0.area == .battery })
        XCTAssertEqual(battery.status, .unknown)
        XCTAssertEqual(battery.completedChecks, 0)
        XCTAssertTrue(battery.headline.contains("Could not be read"))
    }

    func testUnreadableProtectionBlocksSecurityVerification() {
        let results = cleanResults(manual: manual) + [check("security.secureBoot", .security, .unknown)]
        let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false)
        XCTAssertEqual(assessment.recommendation, .buyAfterVerification)
        XCTAssertFalse(assessment.securityVerified)
        XCTAssertTrue(assessment.outstandingChecks.contains("security.secureBoot — could not be read"))
    }

    func testNotSupportedOnlyAreaStaysNeutral() throws {
        let results = cleanResults(manual: manual) + [
            check("thermal.fans", .thermal, .notSupported), check("thermal.sensors", .thermal, .notSupported)
        ]
        let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false)
        XCTAssertEqual(assessment.recommendation, .goodToConsider)
        XCTAssertTrue(assessment.securityVerified)
        XCTAssertEqual(assessment.score, 100)
        XCTAssertTrue(assessment.outstandingChecks.isEmpty)
        let thermal = try XCTUnwrap(assessment.conditions.first { $0.area == .thermal })
        XCTAssertEqual(thermal.status, .notSupported)
        XCTAssertEqual(thermal.headline, "Not available on this Mac.")
    }

    func testMissingOwnershipChecksBlockGoodToConsider() {
        let results = cleanResults(manual: manual).filter { $0.area != .security }
        let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false)
        XCTAssertEqual(assessment.recommendation, .buyAfterVerification)
        XCTAssertFalse(assessment.securityVerified)
    }

    func testNonCriticalFailureIsNegotiate() {
        let results = replacing(cleanResults(manual: manual), with: check("battery.health", .battery, .fail))
        let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false)
        XCTAssertEqual(assessment.recommendation, .negotiatePrice)
        XCTAssertEqual(assessment.failures.map(\.id), ["battery.health"])
    }

    func testManualDefectIsNegotiate() {
        var results = cleanResults(manual: manual).filter { $0.id != ManualTestID.keyboardKeys.resultID }
        results.append(ManualResultFactory.make(.keyboardKeys, status: .fail))
        XCTAssertEqual(PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false).recommendation,
                       .negotiatePrice)
    }

    func testThreeFailedAreasIsDoNotBuy() {
        var results = cleanResults(manual: manual)
        results = replacing(results, with: check("battery.health", .battery, .fail))
        results = replacing(results, with: check("connectivity.wifi", .connectivity, .fail))
        XCTAssertEqual(PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false).recommendation,
                       .negotiatePrice, "Two areas still negotiable")
        results = replacing(results, with: check("thermal.fans", .thermal, .fail))
        XCTAssertEqual(PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false).recommendation,
                       .doNotBuyYet)
    }

    func testThreeFailsInOneAreaStayNegotiable() {
        var results = cleanResults(manual: manual)
        for id in ["battery.health", "battery.cycles", "battery.condition"] {
            results = replacing(results, with: check(id, .battery, .fail))
        }
        XCTAssertEqual(PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false).recommendation,
                       .negotiatePrice)
    }

    func testSpecMismatchIsDoNotBuy() {
        let results = replacing(cleanResults(manual: manual), with: check("hardware.specMatch", .hardware, .fail))
        let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false)
        XCTAssertEqual(assessment.recommendation, .doNotBuyYet)
        XCTAssertTrue(assessment.rationale.contains { $0.contains("logic board swap") })
    }

    func testOutstandingManualTestsAreListed() {
        let assessment = PurchaseDecisionEngine.assess(results: cleanResults(), applicableManualTests: manual, isSimulated: false)
        XCTAssertEqual(assessment.recommendation, .buyAfterVerification)
        XCTAssertEqual(Set(assessment.outstandingChecks), Set(manual.map(\.title)))

        var skipped = cleanResults(manual: manual).filter { $0.id != ManualTestID.displayDeadPixels.resultID }
        skipped.append(ManualResultFactory.make(.displayDeadPixels, status: .notTested))
        let partial = PurchaseDecisionEngine.assess(results: skipped, applicableManualTests: manual, isSimulated: false)
        XCTAssertEqual(partial.recommendation, .buyAfterVerification)
        XCTAssertEqual(partial.outstandingChecks, [ManualTestID.displayDeadPixels.title])
    }

    func testWarningsDependOnArea() {
        let battery = replacing(cleanResults(manual: manual), with: check("battery.cycles", .battery, .warning))
        XCTAssertEqual(PurchaseDecisionEngine.assess(results: battery, applicableManualTests: manual, isSimulated: false).recommendation,
                       .negotiatePrice)
        let ssd = replacing(cleanResults(manual: manual), with: check("storage.nvmeHealth", .storage, .warning))
        XCTAssertEqual(PurchaseDecisionEngine.assess(results: ssd, applicableManualTests: manual, isSimulated: false).recommendation,
                       .negotiatePrice)
        let sip = replacing(cleanResults(manual: manual), with: check("security.sip", .security, .warning))
        XCTAssertEqual(PurchaseDecisionEngine.assess(results: sip, applicableManualTests: manual, isSimulated: false).recommendation,
                       .buyAfterVerification)
    }

    func testCriticalFailureOutranksEverything() {
        var results = cleanResults()
        results = replacing(results, with: check("security.mdm", .security, .fail, critical: true))
        results = replacing(results, with: check("battery.cycles", .battery, .warning))
        let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false)
        XCTAssertEqual(assessment.recommendation, .doNotBuyYet)
    }

    func testSimulatedLeadsRationale() {
        let assessment = PurchaseDecisionEngine.assess(results: cleanResults(manual: manual), applicableManualTests: manual, isSimulated: true)
        XCTAssertEqual(assessment.rationale.first, "Based on SIMULATED demo data — not an assessment of a real Mac.")
        XCTAssertTrue(assessment.basedOnSimulatedData)
    }

    func testScoreIsClampedAndInformational() {
        var results = cleanResults(manual: manual)
        for index in 0..<10 {
            results.append(check("extra.\(index)", .performance, .fail, critical: true))
        }
        let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false)
        XCTAssertEqual(assessment.score, 0)
        XCTAssertEqual(assessment.recommendation, .doNotBuyYet)
    }

    func testConditionsCoverEveryArea() throws {
        let results = replacing(cleanResults(manual: manual), with: check("battery.health", .battery, .fail))
        let assessment = PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual + [.speakerLeft], isSimulated: false)
        XCTAssertEqual(assessment.conditions.map(\.area), InspectionArea.allCases)
        let battery = try XCTUnwrap(assessment.conditions.first { $0.area == .battery })
        XCTAssertEqual(battery.status, .fail)
        XCTAssertTrue(battery.headline.contains("battery.health"))
        let audio = try XCTUnwrap(assessment.conditions.first { $0.area == .audio })
        XCTAssertEqual(audio.status, .notTested)
        XCTAssertEqual(audio.totalChecks, 1)
        XCTAssertEqual(audio.completedChecks, 0)
        let security = try XCTUnwrap(assessment.conditions.first { $0.area == .security })
        XCTAssertEqual(security.status, .pass)
    }

    func testDuplicateIDsKeepLatestResult() {
        var results = cleanResults(manual: manual)
        results.append(check("battery.health", .battery, .fail))
        results.append(check("battery.health", .battery, .pass))
        XCTAssertEqual(PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: false).recommendation,
                       .goodToConsider)
    }
}

extension PurchaseDecisionEngineTests {
    private func assess(_ results: [CheckResult], manual: [ManualTestID] = [.keyboardKeys, .displayDeadPixels],
                        simulated: Bool = false) -> PurchaseAssessment {
        PurchaseDecisionEngine.assess(results: results, applicableManualTests: manual, isSimulated: simulated)
    }

    func testScoreBandBoundaries() {
        let expected: [(Int, InspectionGrade)] = [
            (0, .f), (49, .f), (50, .d), (59, .d), (60, .c), (69, .c), (70, .b), (79, .b), (80, .a), (89, .a), (90, .aPlus), (100, .aPlus)
        ]
        for (score, grade) in expected {
            XCTAssertEqual(PurchaseDecisionEngine.baseGrade(score: score), grade, "score \(score)")
        }
    }

    func testCleanInspectionIsAPlusWithoutCaps() {
        let assessment = assess(cleanResults(manual: manual))
        XCTAssertEqual(assessment.grade, .aPlus)
        XCTAssertTrue(assessment.gradeCapReasons.isEmpty)
        XCTAssertTrue(assessment.buyerVerdict.contains("good buy"))
        XCTAssertFalse(assessment.buyerVerdict.localizedCaseInsensitiveContains("perfect"))
        XCTAssertFalse(assessment.buyerVerdict.localizedCaseInsensitiveContains("guarantee"))
    }

    func testCriticalFailureForcesF() {
        for id in ["security.activationLock", "security.mdm", "security.dep"] {
            let assessment = assess(replacing(cleanResults(manual: manual), with: check(id, .security, .fail, critical: true)))
            XCTAssertEqual(assessment.grade, .f, id)
            XCTAssertTrue(assessment.buyerVerdict.hasPrefix("Do not buy: \(id)"), assessment.buyerVerdict)
            XCTAssertTrue(assessment.gradeCapReasons.contains { $0.contains("critical check failed") }, id)
        }
        let ssd = assess(replacing(cleanResults(manual: manual), with: check("storage.smart", .storage, .fail, critical: true)))
        XCTAssertEqual(ssd.grade, .f)
    }

    func testCriticalFailureOutranksIncomplete() {
        let results = replacing(cleanResults(), with: check("security.mdm", .security, .fail, critical: true))
        let assessment = assess(results, manual: ManualTestID.allCases)
        XCTAssertEqual(assessment.grade, .f)
        XCTAssertTrue(assessment.gradeCapReasons.contains { $0.hasPrefix("Only ") })
    }

    func testUnconfirmedOwnershipIsIncomplete() {
        for status in [TestStatus.unknown, .notTested, .notSupported] {
            let results = replacing(cleanResults(manual: manual), with: check("security.activationLock", .security, status, critical: true))
            let assessment = assess(results)
            XCTAssertEqual(assessment.grade, .incomplete, status.label)
            XCTAssertTrue(assessment.gradeCapReasons.contains("Ownership couldn't be confirmed."), status.label)
            XCTAssertEqual(assessment.buyerVerdict, "Not enough has been checked to grade this Mac yet: ownership couldn't be confirmed.")
        }
        let missing = assess(cleanResults(manual: manual).filter { $0.area != .security })
        XCTAssertEqual(missing.grade, .incomplete)
        XCTAssertTrue(missing.gradeCapReasons.contains("Ownership couldn't be confirmed."))
    }

    func testDisabledProtectionsAreIncomplete() {
        let assessment = assess(replacing(cleanResults(manual: manual), with: check("security.sip", .security, .fail)))
        XCTAssertEqual(assessment.grade, .incomplete)
        XCTAssertTrue(assessment.gradeCapReasons.contains { $0.contains("System protections are disabled") })
    }

    func testCoverageThresholdIsNinetyPercent() {
        XCTAssertTrue(PurchaseDecisionEngine.Coverage(completed: 9, applicable: 10).meetsMinimum)
        XCTAssertTrue(PurchaseDecisionEngine.Coverage(completed: 90, applicable: 100).meetsMinimum)
        XCTAssertFalse(PurchaseDecisionEngine.Coverage(completed: 89, applicable: 100).meetsMinimum)
        XCTAssertEqual(PurchaseDecisionEngine.Coverage(completed: 899, applicable: 1000).percent, 89)
        XCTAssertFalse(PurchaseDecisionEngine.Coverage(completed: 0, applicable: 0).meetsMinimum)

        // 9 completed checks: one pending keeps 90%, two pending drop to 81%.
        let atThreshold = assess(cleanResults(manual: manual) + [check("audio.devices", .audio, .notTested)])
        XCTAssertNotEqual(atThreshold.grade, .incomplete)
        let below = assess(cleanResults(manual: manual) + [
            check("audio.devices", .audio, .notTested), check("camera.devices", .camera, .notTested)
        ])
        XCTAssertEqual(below.grade, .incomplete)
        XCTAssertTrue(below.gradeCapReasons.contains { $0.hasPrefix("Only 81% of checks completed (9 of 11)") }, "\(below.gradeCapReasons)")
        XCTAssertTrue(below.buyerVerdict.hasPrefix("Not enough has been checked to grade this Mac yet: only 81%"))
    }

    func testUnrecordedManualTestsCountAgainstCoverage() {
        let assessment = assess(cleanResults(), manual: ManualTestID.allCases)
        XCTAssertEqual(assessment.grade, .incomplete)
    }

    func testNotSupportedChecksDoNotLowerCoverage() {
        let results = cleanResults(manual: manual) + (0..<5).map { check("thermal.extra\($0)", .thermal, .notSupported) }
        XCTAssertEqual(assess(results).grade, .aPlus)
    }

    func testRecommendationCapsGrade() {
        let negotiate = assess(replacing(cleanResults(manual: manual), with: check("battery.health", .battery, .fail)))
        XCTAssertEqual(negotiate.recommendation, .negotiatePrice)
        XCTAssertEqual(negotiate.score, 88)
        XCTAssertEqual(negotiate.grade, .b)
        XCTAssertTrue(negotiate.gradeCapReasons.contains { $0.contains("NEGOTIATE PRICE") && $0.contains("capped at B") })

        let verify = assess(replacing(cleanResults(manual: manual), with: check("security.sip", .security, .warning)))
        XCTAssertEqual(verify.recommendation, .buyAfterVerification)
        XCTAssertEqual(verify.grade, .a)
        XCTAssertTrue(verify.gradeCapReasons.contains { $0.contains("BUY AFTER VERIFICATION") })

        let doNotBuy = assess(replacing(cleanResults(manual: manual), with: check("hardware.specMatch", .hardware, .fail)))
        XCTAssertEqual(doNotBuy.recommendation, .doNotBuyYet)
        XCTAssertEqual(doNotBuy.grade, .d)
        XCTAssertTrue(doNotBuy.gradeCapReasons.contains { $0.contains("DO NOT BUY YET") && $0.contains("capped at D") })
    }

    func testOnlyGoodToConsiderReachesAPlus() {
        let verify = assess(cleanResults(manual: manual) + [check("display.builtIn", .display, .warning)])
        XCTAssertEqual(verify.score, 96)
        XCTAssertEqual(verify.recommendation, .buyAfterVerification)
        XCTAssertEqual(verify.grade, .a)
    }

    func testManyDefectsScoreFWithoutCriticalFailure() {
        var results = cleanResults(manual: manual)
        let defects: [(String, InspectionArea)] = [
            ("battery.health", .battery), ("battery.cycles", .battery), ("connectivity.wifi", .connectivity),
            ("thermal.fans", .thermal), ("audio.devices", .audio)
        ]
        for (id, area) in defects {
            results = replacing(results, with: check(id, area, .fail))
        }
        let assessment = assess(results)
        XCTAssertEqual(assessment.score, 40)
        XCTAssertEqual(assessment.grade, .f)
        XCTAssertTrue(assessment.buyerVerdict.hasPrefix("Not recommended: too many problems were found, including battery.health"),
                      assessment.buyerVerdict)
    }

    func testSimulatedNoteLeadsCapReasonsButKeepsGrade() {
        let assessment = assess(cleanResults(manual: manual), simulated: true)
        XCTAssertEqual(assessment.grade, .aPlus)
        XCTAssertTrue(assessment.gradeCapReasons.first?.hasPrefix("Based on SIMULATED demo data") ?? false)

        let capped = assess(replacing(cleanResults(manual: manual), with: check("battery.health", .battery, .fail)), simulated: true)
        XCTAssertEqual(capped.grade, .b)
        XCTAssertTrue(capped.gradeCapReasons.first?.hasPrefix("Based on SIMULATED demo data") ?? false)
        XCTAssertEqual(capped.gradeCapReasons.count, 2)
    }

    func testVerdictTextExistsForEveryGrade() {
        let input = PurchaseDecisionEngine.GradeInput(
            score: 0, recommendation: .doNotBuyYet, criticalFailures: [], unconfirmedCritical: [], missingOwnershipChecks: false,
            protectionFailures: [], coverage: PurchaseDecisionEngine.Coverage(completed: 0, applicable: 0), firstFailure: nil,
            isSimulated: false
        )
        for grade in InspectionGrade.allCases {
            let verdict = PurchaseDecisionEngine.verdict(grade, input: input, reasons: [])
            XCTAssertFalse(verdict.isEmpty, grade.label)
            XCTAssertTrue(verdict.hasSuffix("."), grade.label)
            XCTAssertFalse(verdict.localizedCaseInsensitiveContains("perfect"), grade.label)
            XCTAssertFalse(verdict.localizedCaseInsensitiveContains("guaranteed"), grade.label)
        }
        XCTAssertEqual(InspectionGrade.allCases.map(\.label), ["A+", "A", "B", "C", "D", "F", "Incomplete"])
    }
}
