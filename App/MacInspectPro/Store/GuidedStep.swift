import SwiftUI

/// The six stages of the guided pre-purchase workflow.
enum GuidedStep: Int, CaseIterable, Identifiable, Hashable, Codable {
    case detect, collectSpecs, diagnostics, physicalTests, security, report

    var id: Int { rawValue }
    var number: Int { rawValue + 1 }

    var title: String {
        switch self {
        case .detect: "Detect MacBook"
        case .collectSpecs: "Collect Specs"
        case .diagnostics: "Automatic Diagnostics"
        case .physicalTests: "Interactive Physical Tests"
        case .security: "Security Checks"
        case .report: "Generate Report"
        }
    }

    var systemImage: String {
        switch self {
        case .detect: "laptopcomputer"
        case .collectSpecs: "list.bullet.rectangle"
        case .diagnostics: "stethoscope"
        case .physicalTests: "hand.tap"
        case .security: "lock.shield"
        case .report: "doc.richtext"
        }
    }

    var explanation: String {
        switch self {
        case .detect:
            "Reads the model identifier, chip and serial number locally so every later check is compared against the right hardware."
        case .collectSpecs:
            "Matches the detected configuration against the catalog of MacBook models to catch mismatched cores, memory or storage."
        case .diagnostics:
            "Evaluates battery, SSD, display, ports, thermal and security facts collected from macOS. Optional benchmarks verify performance."
        case .physicalTests:
            "Software cannot see dead pixels, sticky keys, a weak speaker or signs of repair and liquid damage. Work through each test below and record what you observe."
        case .security:
            "Ownership locks and device management are the most expensive problems to discover after paying. Review every critical item."
        case .report:
            "Summarises every result into a recommendation you can save as a PDF or share. Nothing is uploaded."
        }
    }

    var next: GuidedStep? { GuidedStep(rawValue: rawValue + 1) }
    var previous: GuidedStep? { GuidedStep(rawValue: rawValue - 1) }
}

/// Progress of a guided step; deliberately separate from `TestStatus` so progress is never mistaken for a PASS.
enum StepState: Hashable {
    case pending, running, partial, complete, attention, skipped

    var label: String {
        switch self {
        case .pending: "Not started"
        case .running: "Running"
        case .partial: "In progress"
        case .complete: "Done"
        case .attention: "Needs attention"
        case .skipped: "Skipped"
        }
    }

    var symbol: String {
        switch self {
        case .pending: "circle"
        case .running: "arrow.triangle.2.circlepath"
        case .partial: "circle.lefthalf.filled"
        case .complete: "checkmark.circle.fill"
        case .attention: "exclamationmark.circle.fill"
        case .skipped: "forward.circle"
        }
    }

    var tint: Color {
        switch self {
        case .pending, .skipped: .secondary
        case .running, .partial: .accentColor
        case .complete: .green
        case .attention: .orange
        }
    }
}
