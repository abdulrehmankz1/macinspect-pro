import CoreGraphics
import CoreText
import Foundation

public enum PDFReportError: Error, LocalizedError, Sendable {
    case contextUnavailable

    public var errorDescription: String? { "The PDF drawing context could not be created." }
}

/// Multi-page US Letter PDF drawn with CoreGraphics + CoreText (no AppKit dependency).
public enum PDFReportGenerator {
    public static func makePDF(_ report: InspectionReport) throws -> Data {
        let firstPass = try render(report, totalPages: nil)
        return try render(report, totalPages: firstPass.pageCount).data
    }

    static func render(_ report: InspectionReport, totalPages: Int?) throws -> (data: Data, pageCount: Int) {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { throw PDFReportError.contextUnavailable }
        var mediaBox = CGRect(origin: .zero, size: PDFCanvas.pageSize)
        let info: [String: String] = [
            kCGPDFContextTitle as String: "MacInspect Pro Inspection Report",
            kCGPDFContextCreator as String: "MacInspect Pro \(report.appVersion)",
            kCGPDFContextSubject as String: subject(report)
        ]
        guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, info as CFDictionary) else {
            throw PDFReportError.contextUnavailable
        }
        let canvas = PDFCanvas(
            context: context, totalPages: totalPages, isSimulated: report.isSimulated,
            runningTitle: ReportContent.modelName(report)
        )
        canvas.beginPage()
        drawCover(report, on: canvas)
        for section in ReportContent.sections(report) {
            drawSection(section, on: canvas)
        }
        let pageCount = canvas.pageNumber
        canvas.finish()
        return (data as Data, pageCount)
    }

    // MARK: - Cover

    static func drawCover(_ report: InspectionReport, on canvas: PDFCanvas) {
        let bandTop: CGFloat = report.isSimulated ? 18 : 0
        canvas.fill(CGRect(x: 0, y: bandTop, width: canvas.pageWidth, height: 118), color: .brand)
        canvas.drawLine(canvas.attributed("MacInspect Pro", font: PDFFont.bold(28), color: .white), x: canvas.margin, baseline: bandTop + 58)
        canvas.drawLine(
            canvas.attributed("Pre-Purchase MacBook Inspection Report", font: PDFFont.regular(13), color: PDFColor.white.withAlpha(0.8)),
            x: canvas.margin, baseline: bandTop + 84
        )
        canvas.drawLine(
            canvas.attributed(ReportContent.dateText(report.inspectionDate), font: PDFFont.regular(10), color: PDFColor.white.withAlpha(0.7)),
            x: canvas.margin, baseline: bandTop + 102
        )
        canvas.cursor = bandTop + 118 + 22

        if report.isSimulated {
            let message = canvas.attributed("SIMULATED DATA", font: PDFFont.bold(12), color: .danger)
            message.append(canvas.attributed(
                "\nThis report was generated in Demo Mode from a simulated profile. It does not describe a real Mac and must not be used for a purchase decision.",
                font: PDFFont.regular(9.5), color: .ink
            ))
            let height = canvas.measure(message, width: canvas.contentWidth - 24) + 16
            canvas.fill(CGRect(x: canvas.margin, y: canvas.cursor, width: canvas.contentWidth, height: height), color: PDFColor.danger.withAlpha(0.08), radius: 6)
            canvas.fill(CGRect(x: canvas.margin, y: canvas.cursor, width: 4, height: height), color: .danger)
            canvas.draw(message, x: canvas.margin + 14, top: canvas.cursor + 8, width: canvas.contentWidth - 24, height: height - 16)
            canvas.cursor += height + 16
        }

        let model = canvas.attributed(ReportContent.modelName(report), font: PDFFont.bold(18))
        canvas.draw(model, x: canvas.margin, top: canvas.cursor, width: canvas.contentWidth, height: canvas.measure(model, width: canvas.contentWidth))
        canvas.cursor += canvas.measure(model, width: canvas.contentWidth) + 10

        drawGradeAndRecommendation(report.assessment, on: canvas)

        drawKeyValues(ReportContent.headerFacts(report).filter { $0.key != "Model" }, on: canvas)
        canvas.cursor += 6
    }

    /// Document subject, also readable by tools that index PDF metadata.
    static func subject(_ report: InspectionReport) -> String {
        "Grade \(report.assessment.grade.label) · \(report.assessment.recommendation.label)"
    }

    /// Large grade tile beside the recommendation badge, then the buyer verdict and any cap reasons.
    static func drawGradeAndRecommendation(_ assessment: PurchaseAssessment, on canvas: PDFCanvas) {
        let tile: CGFloat = 72
        let column = canvas.margin + tile + 16
        let columnWidth = canvas.contentWidth - tile - 16
        canvas.drawLine(canvas.attributed("GRADE", font: PDFFont.bold(8), color: .secondary), x: canvas.margin, baseline: canvas.cursor + 8)
        canvas.drawLine(canvas.attributed("PURCHASE RECOMMENDATION", font: PDFFont.bold(8), color: .secondary), x: column, baseline: canvas.cursor + 8)
        canvas.cursor += 14
        let top = canvas.cursor

        canvas.fill(CGRect(x: canvas.margin, y: top, width: tile, height: tile), color: .grade(assessment.grade), radius: 14)
        let label = assessment.grade.label
        var size: CGFloat = label.count == 1 ? 40 : (label.count == 2 ? 34 : 13)
        var letter = canvas.attributed(label, font: PDFFont.bold(size), color: .white)
        while canvas.lineWidth(letter) > tile - 10 && size > 7 {
            size -= 0.5
            letter = canvas.attributed(label, font: PDFFont.bold(size), color: .white)
        }
        canvas.drawLine(letter, x: canvas.margin + (tile - canvas.lineWidth(letter)) / 2, baseline: top + tile / 2 + size * 0.36)

        let badgeWidth = canvas.badge(
            assessment.recommendation.label, color: .recommendation(assessment.recommendation),
            x: column, top: top, fontSize: 15, minWidth: 220
        )
        let score = canvas.attributed("Informational score \(assessment.score)/100", font: PDFFont.regular(9), color: .secondary)
        canvas.drawLine(score, x: column + badgeWidth + 12, baseline: top + 14)

        var textTop = top + 32
        if !assessment.buyerVerdict.isEmpty {
            let verdict = canvas.attributed(assessment.buyerVerdict, font: PDFFont.bold(10.5), color: .ink)
            let height = canvas.measure(verdict, width: columnWidth)
            canvas.draw(verdict, x: column, top: textTop, width: columnWidth, height: height)
            textTop += height + 4
        }
        canvas.cursor = textTop
        let page = canvas.pageNumber
        for reason in assessment.gradeCapReasons {
            canvas.flow(canvas.attributed("• " + reason, font: PDFFont.regular(8.5), color: .secondary),
                        x: column, width: columnWidth, spacingAfter: 2)
        }
        if canvas.pageNumber == page { canvas.cursor = max(canvas.cursor, top + tile) }
        canvas.cursor += 14
    }

    // MARK: - Sections

    static func drawSection(_ section: ReportSection, on canvas: PDFCanvas) {
        canvas.ensureSpace(64)
        canvas.cursor += 8
        let title = canvas.attributed(section.title, font: PDFFont.bold(14), color: .brand)
        canvas.drawLine(title, x: canvas.margin, baseline: canvas.cursor + 13)
        canvas.cursor += 19
        canvas.rule(at: canvas.cursor, color: .brand, width: 1)
        canvas.cursor += 8
        for block in section.blocks {
            drawBlock(block, on: canvas)
        }
        canvas.cursor += 6
    }

    static func drawBlock(_ block: ReportBlock, on canvas: PDFCanvas) {
        switch block {
        case .paragraph(let text):
            canvas.ensureSpace(28)
            canvas.flow(canvas.attributed(text, font: PDFFont.bold(10.5)), spacingAfter: 5)
        case .note(let text):
            canvas.flow(canvas.attributed(text, font: PDFFont.regular(8.5), color: .secondary), spacingAfter: 6)
        case .keyValues(let pairs):
            drawKeyValues(pairs, on: canvas)
        case .bullets(let items):
            drawBullets(items, on: canvas)
        case .statusRows(let rows):
            drawStatusRows(rows, on: canvas)
        case .table(let headers, let rows):
            drawTable(headers: headers, rows: rows, on: canvas)
        }
    }

    static func drawKeyValues(_ pairs: [ReportKeyValue], on canvas: PDFCanvas) {
        let keyWidth: CGFloat = 170
        let valueWidth = canvas.contentWidth - keyWidth - 8
        for pair in pairs {
            let key = canvas.attributed(pair.key, font: PDFFont.bold(9), color: .secondary)
            let value = canvas.attributed(pair.value, font: PDFFont.regular(9.5))
            let height = max(canvas.measure(key, width: keyWidth), canvas.measure(value, width: valueWidth))
            canvas.ensureSpace(height + 5)
            canvas.draw(key, x: canvas.margin, top: canvas.cursor, width: keyWidth, height: height)
            canvas.draw(value, x: canvas.margin + keyWidth + 8, top: canvas.cursor, width: valueWidth, height: height)
            canvas.cursor += height + 3
            canvas.rule(at: canvas.cursor, width: 0.4)
            canvas.cursor += 2
        }
        canvas.cursor += 6
    }

    static func drawBullets(_ items: [String], on canvas: PDFCanvas) {
        let indent: CGFloat = 14
        for item in items {
            canvas.ensureSpace(14)
            canvas.drawLine(canvas.attributed("•", font: PDFFont.bold(10), color: .secondary), x: canvas.margin + 2, baseline: canvas.cursor + 9.5)
            canvas.flow(
                canvas.attributed(item, font: PDFFont.regular(9.5)),
                x: canvas.margin + indent, width: canvas.contentWidth - indent, spacingAfter: 3
            )
        }
        canvas.cursor += 4
    }

    static func drawStatusRows(_ rows: [ReportStatusRow], on canvas: PDFCanvas) {
        let badgeColumn: CGFloat = 92
        let textWidth = canvas.contentWidth - badgeColumn
        for row in rows {
            let body = canvas.attributed(row.title, font: PDFFont.bold(9.5))
            for detail in row.details {
                body.append(canvas.attributed("\n" + detail, font: PDFFont.regular(8.5), color: .secondary))
            }
            let height = max(canvas.measure(body, width: textWidth), 15)
            let pageCapacity = canvas.bottomLimit - canvas.contentTop
            canvas.ensureSpace(min(height, pageCapacity) + 6)
            canvas.badge(row.status.label, color: .status(row.status), x: canvas.margin, top: canvas.cursor, minWidth: 80)
            if height <= canvas.remaining {
                canvas.draw(body, x: canvas.margin + badgeColumn, top: canvas.cursor, width: textWidth, height: height)
                canvas.cursor += height
            } else {
                canvas.flow(body, x: canvas.margin + badgeColumn, width: textWidth, spacingAfter: 0)
            }
            canvas.cursor += 4
            canvas.rule(at: canvas.cursor, width: 0.4)
            canvas.cursor += 5
        }
        canvas.cursor += 4
    }

    static func drawTable(headers: [String], rows: [[String]], on canvas: PDFCanvas) {
        guard !headers.isEmpty else { return }
        let firstColumn = canvas.contentWidth * 0.34
        let otherColumn = (canvas.contentWidth - firstColumn) / CGFloat(max(headers.count - 1, 1))
        let widths = [firstColumn] + Array(repeating: otherColumn, count: headers.count - 1)
        let padding: CGFloat = 5

        func drawRow(_ cells: [String], header: Bool) {
            let strings = cells.enumerated().map { index, cell in
                canvas.attributed(cell, font: header ? PDFFont.bold(8.5) : (index == 0 ? PDFFont.bold(9) : PDFFont.regular(9)),
                                  color: header ? .secondary : .ink)
            }
            let height = zip(strings, widths).map { canvas.measure($0, width: $1 - padding * 2) }.max() ?? 12
            canvas.ensureSpace(height + padding * 2)
            if header {
                canvas.fill(CGRect(x: canvas.margin, y: canvas.cursor, width: canvas.contentWidth, height: height + padding * 2), color: .tableHeader)
            }
            var x = canvas.margin
            for (string, width) in zip(strings, widths) {
                canvas.draw(string, x: x + padding, top: canvas.cursor + padding, width: width - padding * 2, height: height)
                x += width
            }
            canvas.cursor += height + padding * 2
            canvas.rule(at: canvas.cursor, width: 0.4)
        }

        canvas.ensureSpace(48)
        drawRow(headers, header: true)
        for row in rows {
            let before = canvas.pageNumber
            canvas.ensureSpace(24)
            if canvas.pageNumber != before { drawRow(headers, header: true) }
            drawRow(Array(row.prefix(headers.count)) + Array(repeating: "", count: max(0, headers.count - row.count)), header: false)
        }
        canvas.cursor += 10
    }
}
