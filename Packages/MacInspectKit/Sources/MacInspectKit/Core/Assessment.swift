import Foundation

public enum PurchaseRecommendation: String, Codable, Sendable, Hashable {
    case goodToConsider, buyAfterVerification, negotiatePrice, doNotBuyYet

    public var label: String {
        switch self {
        case .goodToConsider: "GOOD TO CONSIDER"
        case .buyAfterVerification: "BUY AFTER VERIFICATION"
        case .negotiatePrice: "NEGOTIATE PRICE"
        case .doNotBuyYet: "DO NOT BUY YET"
        }
    }
}

/// Buyer-facing condition grade. Capped by rules, so a high score alone never earns a top grade.
public enum InspectionGrade: String, Codable, Sendable, CaseIterable, Hashable {
    case aPlus, a, b, c, d, f, incomplete

    public var label: String {
        switch self {
        case .aPlus: "A+"
        case .a: "A"
        case .b: "B"
        case .c: "C"
        case .d: "D"
        case .f: "F"
        case .incomplete: "Incomplete"
        }
    }
}

public struct AreaCondition: Codable, Sendable, Hashable, Identifiable {
    public var id: InspectionArea { area }
    public var area: InspectionArea
    public var status: TestStatus
    public var headline: String
    public var completedChecks: Int
    public var totalChecks: Int

    public init(area: InspectionArea, status: TestStatus, headline: String, completedChecks: Int, totalChecks: Int) {
        self.area = area; self.status = status; self.headline = headline
        self.completedChecks = completedChecks; self.totalChecks = totalChecks
    }
}

public struct PurchaseAssessment: Codable, Sendable, Hashable {
    public var recommendation: PurchaseRecommendation
    /// Informational 0–100 score; the recommendation is rule-based and never derived from this number alone.
    public var score: Int
    public var conditions: [AreaCondition]
    public var criticalIssues: [CheckResult]
    public var failures: [CheckResult]
    public var warnings: [CheckResult]
    public var outstandingChecks: [String]
    /// Plain-language reasons for the recommendation, most important first.
    public var rationale: [String]
    public var securityVerified: Bool
    public var basedOnSimulatedData: Bool
    public var grade: InspectionGrade
    /// One plain sentence telling the buyer what the grade means and what to do next.
    public var buyerVerdict: String
    /// Why the grade is capped below what the score alone would give, if it is.
    public var gradeCapReasons: [String]

    public init(
        recommendation: PurchaseRecommendation, score: Int, conditions: [AreaCondition], criticalIssues: [CheckResult],
        failures: [CheckResult], warnings: [CheckResult], outstandingChecks: [String], rationale: [String],
        securityVerified: Bool, basedOnSimulatedData: Bool, grade: InspectionGrade = .incomplete,
        buyerVerdict: String = "", gradeCapReasons: [String] = []
    ) {
        self.recommendation = recommendation; self.score = score; self.conditions = conditions
        self.criticalIssues = criticalIssues; self.failures = failures; self.warnings = warnings
        self.outstandingChecks = outstandingChecks; self.rationale = rationale
        self.securityVerified = securityVerified; self.basedOnSimulatedData = basedOnSimulatedData
        self.grade = grade; self.buyerVerdict = buyerVerdict; self.gradeCapReasons = gradeCapReasons
    }
}

public enum SerialPrivacy: String, Codable, Sendable, CaseIterable, Hashable {
    case hidden, masked, full

    public var title: String {
        switch self {
        case .hidden: "Hidden"
        case .masked: "Last 4 characters"
        case .full: "Full serial"
        }
    }
}

public struct InspectionReport: Codable, Sendable, Hashable {
    public var snapshot: SystemSnapshot
    public var modelSpec: MacModelSpec?
    public var results: [CheckResult]
    public var benchmarks: [BenchmarkResult]
    public var assessment: PurchaseAssessment
    public var inspectionDate: Date
    public var inspectorName: String?
    public var serialPrivacy: SerialPrivacy
    public var appVersion: String

    public init(
        snapshot: SystemSnapshot, modelSpec: MacModelSpec?, results: [CheckResult], benchmarks: [BenchmarkResult],
        assessment: PurchaseAssessment, inspectionDate: Date = Date(), inspectorName: String? = nil,
        serialPrivacy: SerialPrivacy = .masked, appVersion: String = "1.0"
    ) {
        self.snapshot = snapshot; self.modelSpec = modelSpec; self.results = results; self.benchmarks = benchmarks
        self.assessment = assessment; self.inspectionDate = inspectionDate; self.inspectorName = inspectorName
        self.serialPrivacy = serialPrivacy; self.appVersion = appVersion
    }

    public var isSimulated: Bool { snapshot.isSimulated || results.contains { $0.isSimulated } || benchmarks.contains { $0.isSimulated } }
}
