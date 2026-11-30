import Foundation

/// Shareable plain-text summary of an inspection (Messages, Mail, notes).
public enum ReportTextBuilder {
    public static func plainText(_ report: InspectionReport) -> String {
        var lines: [String] = []
        if report.isSimulated {
            lines.append("*** SIMULATED DATA — demo report, not a real inspection ***")
            lines.append("")
        }
        lines.append("MacInspect Pro — Pre-Purchase Inspection Report")
        lines.append(String(repeating: "=", count: 48))
        for fact in ReportContent.headerFacts(report) {
            lines.append("\(fact.key): \(fact.value)")
        }
        lines.append("")
        lines.append("GRADE: \(report.assessment.grade.label)")
        if !report.assessment.buyerVerdict.isEmpty { lines.append(report.assessment.buyerVerdict) }
        lines.append(contentsOf: report.assessment.gradeCapReasons.map { "  • \($0)" })
        lines.append("RECOMMENDATION: \(report.assessment.recommendation.label)")
        for section in ReportContent.sections(report) {
            lines.append("")
            lines.append(section.title.uppercased())
            lines.append(String(repeating: "-", count: section.title.count))
            for block in section.blocks {
                lines.append(contentsOf: render(block))
            }
        }
        if report.isSimulated {
            lines.append("")
            lines.append("SIMULATED DATA — generated in Demo Mode. Do not use for a purchase decision.")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func render(_ block: ReportBlock) -> [String] {
        switch block {
        case .paragraph(let text):
            return [text]
        case .note(let text):
            return ["Note: \(text)"]
        case .keyValues(let pairs):
            return pairs.map { "  \($0.key): \($0.value)" }
        case .bullets(let items):
            return items.map { "  • \($0)" }
        case .statusRows(let rows):
            return rows.flatMap { row in
                ["  [\(row.status.label)] \(row.title)"] + row.details.map { "      \($0)" }
            }
        case .table(let headers, let rows):
            return ["  " + headers.joined(separator: " | ")] + rows.map { "  " + $0.joined(separator: " | ") }
        }
    }
}
