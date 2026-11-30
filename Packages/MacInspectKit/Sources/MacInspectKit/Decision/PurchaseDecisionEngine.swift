import Foundation

/// Rule-based purchase recommendation; the score is informational and never drives the verdict on its own.
public enum PurchaseDecisionEngine {
    static let simulatedNotice = "Based on SIMULATED demo data — not an assessment of a real Mac."
    static let ownershipCheckIDs = ["security.activationLock", "security.mdm", "security.dep"]
    /// SIP and Secure Boot: when lowered, every software reading (ownership included) could be spoofed.
    static let protectionCheckIDs: Set<String> = ["security.sip", "security.secureBoot"]
    static let protectionsDisabledRationale = "System protections are disabled: software readings, including ownership checks, may be falsified."
    static let specMismatchIDs: Set<String> = ["hardware.specMatch", "hardware.cpuCores", "hardware.gpuCores"]
    /// Warnings in these checks reflect wear that costs money, so they justify negotiating.
    static let negotiableWarningIDs: Set<String> = [
        "battery.health", "battery.cycles", "battery.condition", "storage.smart", "storage.nvmeHealth"
    ]
    static let unreadableSuffix = " — could not be read"
    static let eraseAdvice = "Before paying: the seller signs out of Find My / removes the Mac from their Apple Account, erases it, and you complete online Setup Assistant (no Activation Lock or Remote Management screen should appear)."

    public static func assess(results: [CheckResult], applicableManualTests: [ManualTestID], isSimulated: Bool) -> PurchaseAssessment {
        let results = deduplicated(results)
        let byID = Dictionary(results.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })

        let protectionIssues = results.filter { protectionCheckIDs.contains($0.id) && ($0.status == .warning || $0.status == .fail) }
        // Lowered protections cap the verdict at "verify"; on their own they never force DO NOT BUY YET.
        let protectionFailures = protectionIssues.filter { $0.status == .fail }
        let criticalFailures = results.filter { $0.isCritical && $0.status == .fail && !protectionCheckIDs.contains($0.id) }
        let failures = results.filter { $0.status == .fail }
        let nonCriticalFailures = failures.filter { !$0.isCritical && !protectionCheckIDs.contains($0.id) }
        let warnings = results.filter { $0.status == .warning }
        let criticalUnverified = results.filter { $0.isCritical && $0.status != .pass && $0.status != .fail }
        let missingOwnershipChecks = ownershipCheckIDs.filter { byID[$0] == nil }
        let outstandingManual = applicableManualTests.filter { test in
            guard let result = byID[test.resultID] else { return true }
            return result.status == .notTested
        }
        let outstandingAutomatic = results.filter { $0.status == .notTested && $0.source != .manual }
        // Unreadable non-critical checks are neither passes nor failures; they still need a manual look.
        let nonCriticalUnknown = results.filter { !$0.isCritical && $0.status == .unknown }

        var recommendation = PurchaseRecommendation.goodToConsider
        var rationale: [String] = []
        if isSimulated { rationale.append(simulatedNotice) }

        if !criticalFailures.isEmpty {
            recommendation = worse(recommendation, .doNotBuyYet)
            rationale += criticalFailures.map { "Critical: \($0.title) — \($0.summary)" }
        }

        let specMismatch = nonCriticalFailures.filter { specMismatchIDs.contains($0.id) }
        let failedAreas = Set(nonCriticalFailures.map(\.area))
        if !specMismatch.isEmpty {
            recommendation = worse(recommendation, .doNotBuyYet)
            rationale.append("Hardware configuration does not match any factory configuration for this model — possible logic board swap or misreported listing.")
        }
        if failedAreas.count >= 3 {
            recommendation = worse(recommendation, .doNotBuyYet)
            let areaNames = failedAreas.map { $0.title }.sorted().joined(separator: ", ")
            rationale.append("Defects found in \(failedAreas.count) different areas: \(areaNames).")
        }
        let otherFailures = nonCriticalFailures.filter { !specMismatchIDs.contains($0.id) }
        if !otherFailures.isEmpty {
            recommendation = worse(recommendation, .negotiatePrice)
            rationale += otherFailures.map { "Defect: \($0.title) — \($0.summary) Negotiate the repair cost." }
        }

        if !criticalUnverified.isEmpty || !missingOwnershipChecks.isEmpty {
            recommendation = worse(recommendation, .buyAfterVerification)
            rationale += criticalUnverified.map { (result: CheckResult) -> String in
                let state = result.status == .unknown ? "could not be read" : "is \(result.status.label.lowercased())"
                return "Verify: \(result.title) \(state) — \(result.summary)"
            }
            if !missingOwnershipChecks.isEmpty {
                rationale.append("Ownership and management checks (Activation Lock, MDM, DEP) have not run.")
            }
            rationale.append("Ownership cannot be confirmed by software alone: the seller must remove the Mac from their Apple Account, then erase it and complete online Setup Assistant in front of you.")
        }

        if !protectionIssues.isEmpty {
            // Ordering (best → worst): goodToConsider < buyAfterVerification < negotiatePrice < doNotBuyYet; `worse` never improves a verdict.
            recommendation = worse(recommendation, .buyAfterVerification)
            rationale.append(protectionsDisabledRationale)
        }

        if !outstandingManual.isEmpty {
            recommendation = worse(recommendation, .buyAfterVerification)
            let testNames = outstandingManual.map { $0.title }.joined(separator: ", ")
            rationale.append("Complete the remaining hands-on tests: \(testNames).")
        }

        if !nonCriticalUnknown.isEmpty {
            recommendation = worse(recommendation, .buyAfterVerification)
            let names = nonCriticalUnknown.map { $0.title }.joined(separator: ", ")
            rationale.append("Could not be read on this Mac, verify by hand: \(names).")
        }

        let nonCriticalWarnings = warnings.filter { !$0.isCritical }
        let negotiable = nonCriticalWarnings.filter { negotiableWarningIDs.contains($0.id) }
        let otherWarnings = nonCriticalWarnings.filter { !negotiableWarningIDs.contains($0.id) }
        if !negotiable.isEmpty {
            recommendation = worse(recommendation, .negotiatePrice)
            rationale += negotiable.map { "Wear: \($0.title) — \($0.summary) Use it to negotiate." }
        }
        if !otherWarnings.isEmpty {
            recommendation = worse(recommendation, .buyAfterVerification)
            rationale += otherWarnings.map { "Check: \($0.title) — \($0.summary)" }
        }

        if recommendation == .goodToConsider {
            rationale.append("All checks completed with no failures or critical issues.")
        }
        rationale.append(eraseAdvice)

        let manualTitles: [String] = outstandingManual.map { $0.title }
        let unverifiedTitles: [String] = criticalUnverified.filter { $0.status == .notTested }.map { $0.title }
        let unreadable: [CheckResult] = criticalUnverified.filter { $0.status == .unknown } + nonCriticalUnknown
        let unreadableTitles: [String] = unreadable.map { $0.title + unreadableSuffix }
        let automaticTitles: [String] = outstandingAutomatic.filter { !$0.isCritical }.map { $0.title }
        let outstanding = manualTitles + unverifiedTitles + unreadableTitles + automaticTitles

        let securityCritical = results.filter { $0.area == .security && $0.isCritical }
        let protectionsUnreadable = results.contains { protectionCheckIDs.contains($0.id) && $0.status == .unknown }
        let securityVerified = missingOwnershipChecks.isEmpty && protectionIssues.isEmpty && !protectionsUnreadable
            && !securityCritical.isEmpty && securityCritical.allSatisfy { $0.status == .pass }

        let finalScore = score(criticalFailures: criticalFailures.count, failures: nonCriticalFailures.count, warnings: warnings.count,
                               criticalUnverified: criticalUnverified.count + missingOwnershipChecks.count + protectionFailures.count,
                               outstanding: outstandingManual.count + outstandingAutomatic.count + nonCriticalUnknown.count)
        let gradeInput = GradeInput(
            score: finalScore, recommendation: recommendation, criticalFailures: criticalFailures,
            unconfirmedCritical: criticalUnverified.filter { $0.status != .warning },
            missingOwnershipChecks: !missingOwnershipChecks.isEmpty, protectionFailures: protectionFailures,
            coverage: coverage(results: results, outstandingManual: outstandingManual, byID: byID),
            firstFailure: failures.first, isSimulated: isSimulated
        )
        let graded = grade(gradeInput)

        return PurchaseAssessment(
            recommendation: recommendation,
            score: finalScore,
            conditions: conditions(results: results, outstandingManual: outstandingManual, byID: byID),
            criticalIssues: criticalFailures + protectionFailures + criticalUnverified,
            failures: failures,
            warnings: warnings,
            outstandingChecks: outstanding,
            rationale: rationale,
            securityVerified: securityVerified,
            basedOnSimulatedData: isSimulated,
            grade: graded.grade,
            buyerVerdict: graded.verdict,
            gradeCapReasons: graded.capReasons
        )
    }

    // MARK: Grade

    /// Minimum share of applicable checks (pass/warning/fail) needed before any letter grade is given.
    static let minimumCoveragePercent = 90

    struct Coverage: Equatable {
        var completed: Int
        var applicable: Int

        /// Rounded down so a value just under the threshold is never displayed as meeting it.
        var percent: Int { applicable == 0 ? 0 : completed * 100 / applicable }
        var meetsMinimum: Bool { applicable > 0 && completed * 100 >= applicable * PurchaseDecisionEngine.minimumCoveragePercent }
    }

    struct GradeInput {
        var score: Int
        var recommendation: PurchaseRecommendation
        var criticalFailures: [CheckResult]
        /// Critical checks with no definitive reading (unknown, not tested or not supported).
        var unconfirmedCritical: [CheckResult]
        var missingOwnershipChecks: Bool
        var protectionFailures: [CheckResult]
        var coverage: Coverage
        var firstFailure: CheckResult?
        var isSimulated: Bool
    }

    /// Applicable = every recorded check except NOT SUPPORTED, plus applicable manual tests never recorded.
    static func coverage(results: [CheckResult], outstandingManual: [ManualTestID], byID: [String: CheckResult]) -> Coverage {
        let unrecordedManual = outstandingManual.filter { byID[$0.resultID] == nil }.count
        let applicable = results.filter { $0.status != .notSupported }
        return Coverage(completed: applicable.filter { $0.status.isCompleted }.count, applicable: applicable.count + unrecordedManual)
    }

    /// Score bands before caps: 90–100 A+, 80–89 A, 70–79 B, 60–69 C, 50–59 D, below 50 F.
    static func baseGrade(score: Int) -> InspectionGrade {
        switch score {
        case 90...: .aPlus
        case 80..<90: .a
        case 70..<80: .b
        case 60..<70: .c
        case 50..<60: .d
        default: .f
        }
    }

    /// Best letter grade each recommendation allows; only GOOD TO CONSIDER can reach A+.
    static func gradeCeiling(_ recommendation: PurchaseRecommendation) -> InspectionGrade {
        switch recommendation {
        case .goodToConsider: .aPlus
        case .buyAfterVerification: .a
        case .negotiatePrice: .b
        case .doNotBuyYet: .d
        }
    }

    /// Letter order from best to worst; Incomplete sits outside the scale.
    static func letterRank(_ grade: InspectionGrade) -> Int {
        switch grade {
        case .aPlus: 0
        case .a: 1
        case .b: 2
        case .c: 3
        case .d: 4
        case .f: 5
        case .incomplete: 6
        }
    }

    /// Caps in order: critical FAIL → F; unconfirmed ownership or coverage below 90% → Incomplete; recommendation ceiling.
    static func grade(_ input: GradeInput) -> (grade: InspectionGrade, verdict: String, capReasons: [String]) {
        var reasons: [String] = []
        if input.isSimulated { reasons.append(simulatedNotice) }
        var result = baseGrade(score: input.score)

        let ownershipUnconfirmed = input.missingOwnershipChecks
            || input.unconfirmedCritical.contains { ownershipCheckIDs.contains($0.id) }
        let otherUnconfirmed = input.unconfirmedCritical.filter { !ownershipCheckIDs.contains($0.id) }
        var incompleteReasons: [String] = []
        if ownershipUnconfirmed { incompleteReasons.append("Ownership couldn't be confirmed.") }
        if !input.protectionFailures.isEmpty {
            incompleteReasons.append("System protections are disabled, so ownership readings can't be trusted.")
        }
        incompleteReasons += otherUnconfirmed.map { "A critical check couldn't be completed: \($0.title)." }
        if !input.coverage.meetsMinimum {
            incompleteReasons.append("Only \(input.coverage.percent)% of checks completed (\(input.coverage.completed) of \(input.coverage.applicable)); at least \(minimumCoveragePercent)% is needed for a grade.")
        }

        if !input.criticalFailures.isEmpty {
            // A known disqualifier outranks Incomplete: the buyer already knows enough to walk away.
            result = .f
            let titles = input.criticalFailures.map(\.title).joined(separator: ", ")
            reasons.append("A critical check failed (\(titles)), so the grade is F.")
            reasons += incompleteReasons
        } else if !incompleteReasons.isEmpty {
            result = .incomplete
            reasons += incompleteReasons
        } else {
            let ceiling = gradeCeiling(input.recommendation)
            if letterRank(ceiling) > letterRank(result) {
                result = ceiling
                reasons.append("The recommendation is \(input.recommendation.label), so the grade is capped at \(ceiling.label).")
            }
        }
        return (result, verdict(result, input: input, reasons: reasons), reasons)
    }

    static func verdict(_ grade: InspectionGrade, input: GradeInput, reasons: [String]) -> String {
        switch grade {
        case .aPlus:
            return "This MacBook passed every check we could run. It looks like a good buy — still complete the erase and online setup before paying."
        case .a:
            return "Good condition with minor notes. Reasonable to buy after the verification steps."
        case .b:
            return "Usable, but has issues worth a lower price."
        case .c, .d:
            return "Significant issues. Negotiate hard or walk away."
        case .f:
            if let critical = input.criticalFailures.first { return "Do not buy: \(sentence(critical.title, critical.summary))" }
            // Score-only F: no single disqualifier, so advise walking away rather than an absolute "do not buy".
            let example = input.firstFailure.map { ", including \(sentence($0.title, $0.summary))" } ?? "."
            return "Not recommended: too many problems were found\(example) Walk away unless the price covers every repair."
        case .incomplete:
            let reason = reasons.first(where: { $0 != simulatedNotice }) ?? "too few checks have been completed."
            return "Not enough has been checked to grade this Mac yet: \(lowercasingFirst(reason))"
        }
    }

    /// "Title — summary." with exactly one closing period.
    static func sentence(_ title: String, _ summary: String) -> String {
        var trimmed = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix(".") { trimmed.removeLast() }
        return trimmed.isEmpty ? "\(title)." : "\(title) — \(trimmed)."
    }

    /// Lowercases a leading capital unless it starts an acronym such as "SSD".
    static func lowercasingFirst(_ text: String) -> String {
        let characters = Array(text)
        guard characters.count > 1, characters[0].isUppercase, !characters[1].isUppercase else { return text }
        return characters[0].lowercased() + String(characters.dropFirst())
    }

    // MARK: Helpers

    static func severity(_ recommendation: PurchaseRecommendation) -> Int {
        switch recommendation {
        case .goodToConsider: 0
        case .buyAfterVerification: 1
        case .negotiatePrice: 2
        case .doNotBuyYet: 3
        }
    }

    static func worse(_ lhs: PurchaseRecommendation, _ rhs: PurchaseRecommendation) -> PurchaseRecommendation {
        severity(rhs) > severity(lhs) ? rhs : lhs
    }

    /// Keeps the last result for each id while preserving first-seen order.
    static func deduplicated(_ results: [CheckResult]) -> [CheckResult] {
        var latest: [String: CheckResult] = [:]
        var order: [String] = []
        for result in results {
            if latest[result.id] == nil { order.append(result.id) }
            latest[result.id] = result
        }
        return order.compactMap { latest[$0] }
    }

    /// Unknown readings cost like unverified checks: critical ones via `criticalUnverified`, others via `outstanding`.
    static func score(criticalFailures: Int, failures: Int, warnings: Int, criticalUnverified: Int, outstanding: Int) -> Int {
        let defects: Int = criticalFailures * 40 + failures * 12 + warnings * 4
        let gaps: Int = criticalUnverified * 5 + outstanding * 2
        let raw = 100 - defects - gaps
        return min(100, max(0, raw))
    }

    static func conditions(results: [CheckResult], outstandingManual: [ManualTestID], byID: [String: CheckResult]) -> [AreaCondition] {
        InspectionArea.allCases.map { area in
            let areaResults = results.filter { $0.area == area }
            let unrecorded = outstandingManual.filter { $0.area == area && byID[$0.resultID] == nil }.count
            let total = areaResults.count + unrecorded
            let completed = areaResults.filter { $0.status.isCompleted }.count
            let status: TestStatus = areaResults.isEmpty ? .notTested
                : (unrecorded > 0 && areaResults.rolledUpStatus == .notSupported ? .notTested : areaResults.rolledUpStatus)
            return AreaCondition(area: area, status: status,
                                 headline: headline(areaResults, total: total, completed: completed),
                                 completedChecks: completed, totalChecks: total)
        }
    }

    static func headline(_ results: [CheckResult], total: Int, completed: Int) -> String {
        guard total > 0 else { return "No checks run yet." }
        let failed = results.filter { $0.status == .fail }
        let warned = results.filter { $0.status == .warning }
        let unreadable = results.filter { $0.status == .unknown }
        if let first = failed.first {
            return failed.count == 1 ? "Failed: \(first.title)." : "\(failed.count) failures, including \(first.title)."
        }
        if let first = warned.first {
            return warned.count == 1 ? "Warning: \(first.title)." : "\(warned.count) warnings, including \(first.title)."
        }
        if let first = unreadable.first {
            return unreadable.count == 1 ? "Could not be read: \(first.title)." : "Some readings could not be taken, including \(first.title)."
        }
        if completed == 0 {
            return results.allSatisfy({ $0.status == .notSupported }) && total == results.count
                ? "Not available on this Mac." : "Not tested yet."
        }
        if completed < total { return "\(completed) of \(total) checks passed; the rest are pending or unavailable." }
        return total == 1 ? "Check passed." : "All \(total) checks passed."
    }
}
