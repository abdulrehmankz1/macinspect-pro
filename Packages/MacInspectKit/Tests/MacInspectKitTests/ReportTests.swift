import CoreGraphics
import Foundation
import XCTest
@testable import MacInspectKit

final class ReportTests: XCTestCase {
    func testPDFIsValidAndMultiPage() throws {
        let data = try PDFReportGenerator.makePDF(Self.makeReport(DemoProfiles.all[0]))
        XCTAssertEqual(String(decoding: data.prefix(4), as: UTF8.self), "%PDF")
        let provider = try XCTUnwrap(CGDataProvider(data: data as CFData))
        let document = try XCTUnwrap(CGPDFDocument(provider))
        XCTAssertGreaterThanOrEqual(document.numberOfPages, 2)
    }

    func testEveryDemoProfileRenders() throws {
        for profile in DemoProfiles.all {
            for privacy in SerialPrivacy.allCases {
                let data = try PDFReportGenerator.makePDF(Self.makeReport(profile, privacy: privacy))
                XCTAssertGreaterThan(data.count, 1_000, profile.id)
            }
        }
    }

    func testSimulatedReportTextIsLabelled() {
        let text = ReportTextBuilder.plainText(Self.makeReport(DemoProfiles.all[2]))
        XCTAssertTrue(text.contains("SIMULATED DATA"))
        XCTAssertTrue(text.contains(PurchaseRecommendation.negotiatePrice.label))
    }

    func testRealReportTextHasNoSimulatedBanner() {
        var report = Self.makeReport(DemoProfiles.all[5], simulated: false)
        report.assessment.basedOnSimulatedData = false
        XCTAssertFalse(report.isSimulated)
        XCTAssertFalse(ReportTextBuilder.plainText(report).contains("SIMULATED DATA"))
    }

    func testMaskedSerialNeverRevealsFullSerial() throws {
        for profile in DemoProfiles.all {
            let serial = try XCTUnwrap(profile.snapshot.hardware.serialNumber)
            let masked = ReportTextBuilder.plainText(Self.makeReport(profile, privacy: .masked))
            XCTAssertFalse(masked.contains(serial), profile.id)
            XCTAssertTrue(masked.contains(String(serial.suffix(4))), profile.id)

            let hidden = ReportTextBuilder.plainText(Self.makeReport(profile, privacy: .hidden))
            XCTAssertFalse(hidden.contains(String(serial.suffix(4))), profile.id)

            let full = ReportTextBuilder.plainText(Self.makeReport(profile, privacy: .full))
            XCTAssertTrue(full.contains(serial), profile.id)
        }
    }

    func testOwnershipGuidanceAndDisclaimerIncluded() {
        let text = ReportTextBuilder.plainText(Self.makeReport(DemoProfiles.all[4]))
        XCTAssertTrue(text.contains("Setup Assistant"))
        XCTAssertTrue(text.contains("Software cannot detect every defect"))
        XCTAssertTrue(text.contains("Metal correctness check passed"))
    }

    func testStatusLegendCoversEveryStatus() {
        XCTAssertEqual(ReportContent.statusLegend.map(\.status), TestStatus.allCases)
        let text = ReportTextBuilder.plainText(Self.makeReport(DemoProfiles.all[0]))
        XCTAssertTrue(text.contains(ReportContent.statusLegendTitle))
        for status in TestStatus.allCases {
            XCTAssertTrue(text.contains("[\(status.label)] \(ReportContent.statusMeaning(status))"), status.label)
        }
        XCTAssertTrue(text.contains("[UNKNOWN] Could not be read on this Mac"))
        XCTAssertTrue(text.contains("[NOT SUPPORTED] The feature is not present on this model"))
    }

    func testUnknownResultIsShownDistinctly() throws {
        var report = Self.makeReport(DemoProfiles.all[2])
        report.results.append(CheckResult(
            id: "security.secureBoot", area: .security, title: "Secure Boot", status: .unknown,
            summary: "Secure Boot policy could not be read."
        ))
        let text = ReportTextBuilder.plainText(report)
        XCTAssertTrue(text.contains("[UNKNOWN] Secure Boot"))
        let data = try PDFReportGenerator.makePDF(report)
        XCTAssertEqual(String(decoding: data.prefix(4), as: UTF8.self), "%PDF")

        func components(_ color: PDFColor) -> [CGFloat] { [color.red, color.green, color.blue] }
        let unknown = components(PDFColor.status(.unknown))
        XCTAssertNotEqual(unknown, components(PDFColor.status(.warning)))
        XCTAssertNotEqual(unknown, components(PDFColor.status(.notTested)))
        XCTAssertNotEqual(unknown, components(PDFColor.status(.notSupported)))
    }

    // MARK: - Fixtures

    static func makeReport(_ profile: DemoProfile, privacy: SerialPrivacy = .masked, simulated: Bool = true) -> InspectionReport {
        var snapshot = profile.snapshot
        snapshot.isSimulated = simulated
        let serial = snapshot.hardware.serialNumber ?? ""
        var results = profile.manualResults
        results.append(CheckResult(
            id: "hardware.serial", area: .hardware, title: "Serial Number", status: .pass,
            summary: "Serial number read from the system.", evidence: [Evidence("Serial", serial, isSensitive: true)],
            isSimulated: simulated
        ))
        results.append(CheckResult(
            id: "security.activationLock", area: .security, title: "Activation Lock", status: .warning,
            summary: "Activation Lock state could not be confirmed.", limitations: ["Local indicator only."],
            recommendation: "Erase and complete online Setup Assistant before paying.", isCritical: true, isSimulated: simulated
        ))
        results = results.map { result in
            var copy = result
            copy.isSimulated = simulated
            return copy
        }
        let failures = results.filter { $0.status == .fail }
        let warnings = results.filter { $0.status == .warning }
        let assessment = PurchaseAssessment(
            recommendation: .negotiatePrice, score: 72,
            conditions: InspectionArea.allCases.map { area in
                let areaResults = results.filter { $0.area == area }
                return AreaCondition(
                    area: area, status: areaResults.rolledUpStatus, headline: "\(areaResults.count) checks recorded.",
                    completedChecks: areaResults.filter { $0.status.isCompleted }.count, totalChecks: max(areaResults.count, 1)
                )
            },
            criticalIssues: results.filter { $0.isCritical }, failures: failures, warnings: warnings,
            outstandingChecks: ["Bluetooth Device", "External Display Output"],
            rationale: ["Battery is worn.", "Activation Lock must be verified."],
            securityVerified: false, basedOnSimulatedData: simulated
        )
        let benchmarks = profile.benchmarks.map { benchmark in
            var copy = benchmark
            copy.isSimulated = simulated
            return copy
        }
        return InspectionReport(
            snapshot: snapshot, modelSpec: nil, results: results, benchmarks: benchmarks,
            assessment: assessment, inspectionDate: Date(timeIntervalSince1970: 1_764_000_000),
            inspectorName: "Test Inspector", serialPrivacy: privacy, appVersion: "1.0"
        )
    }
}

extension ReportTests {
    func testGradeAppearsInTextSectionsAndPDF() throws {
        for grade in InspectionGrade.allCases {
            var report = Self.makeReport(DemoProfiles.all[1])
            report.assessment.grade = grade
            report.assessment.buyerVerdict = "Verdict for grade \(grade.label)."
            report.assessment.gradeCapReasons = ["Cap reason for \(grade.label)."]

            let text = ReportTextBuilder.plainText(report)
            XCTAssertTrue(text.contains("GRADE: \(grade.label)\n"), grade.label)
            XCTAssertTrue(text.contains("Verdict for grade \(grade.label)."), grade.label)
            XCTAssertTrue(text.contains("Cap reason for \(grade.label)."), grade.label)

            let section = ReportContent.recommendation(report)
            let paragraphs = section.blocks.compactMap { block -> String? in
                if case .paragraph(let value) = block { return value }
                return nil
            }
            XCTAssertTrue(paragraphs.contains { $0.hasPrefix("Grade: \(grade.label) ·") }, grade.label)

            let data = try PDFReportGenerator.makePDF(report)
            let provider = try XCTUnwrap(CGDataProvider(data: data as CFData))
            let document = try XCTUnwrap(CGPDFDocument(provider))
            let info = try XCTUnwrap(document.info)
            var subject: CGPDFStringRef?
            XCTAssertTrue(CGPDFDictionaryGetString(info, "Subject", &subject), grade.label)
            let subjectText = try XCTUnwrap(subject.flatMap { CGPDFStringCopyTextString($0) }) as String
            XCTAssertTrue(subjectText.hasPrefix("Grade \(grade.label) "), subjectText)
        }
    }

    func testGradeExplanationInLegend() {
        let text = ReportTextBuilder.plainText(Self.makeReport(DemoProfiles.all[0]))
        XCTAssertTrue(text.contains(ReportContent.gradeExplanationTitle))
        XCTAssertTrue(text.contains("90–100 A+, 80–89 A, 70–79 B, 60–69 C, 50–59 D, below 50 F"))
        XCTAssertTrue(text.contains("not a guarantee"))
    }

    func testPDFColorsPerGrade() {
        func components(_ color: PDFColor) -> [CGFloat] { [color.red, color.green, color.blue] }
        XCTAssertEqual(components(.grade(.aPlus)), components(.success))
        XCTAssertEqual(components(.grade(.a)), components(.success))
        XCTAssertEqual(components(.grade(.b)), components(.info))
        XCTAssertEqual(components(.grade(.c)), components(.caution))
        XCTAssertEqual(components(.grade(.d)), components(.caution))
        XCTAssertEqual(components(.grade(.f)), components(.danger))
        XCTAssertEqual(components(.grade(.incomplete)), components(.neutral))
    }

    func testEngineGradedDemoReportRenders() throws {
        for profile in DemoProfiles.all {
            var report = Self.makeReport(profile)
            report.assessment = DemoTests.assess(profile)
            XCTAssertTrue(ReportTextBuilder.plainText(report).contains("GRADE: \(report.assessment.grade.label)"), profile.id)
            XCTAssertGreaterThan(try PDFReportGenerator.makePDF(report).count, 1_000, profile.id)
        }
    }
}
