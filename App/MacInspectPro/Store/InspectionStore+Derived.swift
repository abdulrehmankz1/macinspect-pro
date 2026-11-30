import Foundation
import MacInspectKit

/// Completed vs. total checks, including applicable manual tests.
struct InspectionProgress: Hashable {
    var completed: Int
    var total: Int

    var fraction: Double { total == 0 ? 0 : Double(completed) / Double(total) }
}

/// Read-only projections of the store used by several screens.
extension InspectionStore {
    var hasInspectionData: Bool { snapshot != nil || !results.isEmpty }

    var deviceSummary: DeviceSummary? {
        snapshot.map { DeviceSummary(snapshot: $0, spec: modelSpec) }
    }

    func checks(in areas: [InspectionArea], sources: Set<ResultSource>? = nil) -> [CheckResult] {
        orderedResults.filter { result in
            areas.contains(result.area) && (sources.map { $0.contains(result.source) } ?? true)
        }
    }

    func status(for item: SidebarItem) -> TestStatus {
        item.areas.isEmpty ? .notTested : checks(in: item.areas).rolledUpStatus
    }

    func manualTests(in areas: [InspectionArea]) -> [ManualTestID] {
        applicableManualTests.filter { areas.contains($0.area) }
    }

    var pendingManualTests: [ManualTestID] {
        applicableManualTests.filter { (result(for: $0)?.status ?? .notTested) == .notTested }
    }

    /// UNKNOWN counts as checked (attempted, unresolved): it advances progress but is surfaced separately.
    var progress: InspectionProgress {
        let measured = results.values.filter { $0.source != .manual }
        let manual = applicableManualTests
        let measuredDone = measured.filter { $0.status != .notTested }.count
        let manualDone = manual.count - pendingManualTests.count
        return InspectionProgress(completed: measuredDone + manualDone, total: measured.count + manual.count)
    }

    func progress(for item: SidebarItem) -> InspectionProgress {
        let measured = checks(in: item.areas).filter { $0.source != .manual }
        let manual = manualTests(in: item.areas)
        let manualDone = manual.filter { (result(for: $0)?.status ?? .notTested) != .notTested }.count
        return InspectionProgress(
            completed: measured.filter { $0.status != .notTested }.count + manualDone,
            total: measured.count + manual.count
        )
    }

    /// Critical checks (ownership, management, data-loss risk) that have not passed, worst first.
    var criticalConcerns: [CheckResult] {
        Self.worstFirst(orderedResults.filter { $0.isCritical && $0.status != .pass })
    }

    /// Checks that should be readable on this Mac but whose reading failed.
    var unknownReadings: [CheckResult] {
        orderedResults.filter { $0.status == .unknown }
    }

    /// Stable sort by severity: fail, warning, unknown, not tested, not supported, pass.
    static func worstFirst(_ items: [CheckResult]) -> [CheckResult] {
        items.enumerated().sorted { lhs, rhs in
            let left = lhs.element.status.severity, right = rhs.element.status.severity
            return left == right ? lhs.offset < rhs.offset : left > right
        }.map { $0.element }
    }

    func stepState(for step: GuidedStep) -> StepState {
        let state: StepState
        switch step {
        case .detect:
            if isCollecting { state = .running }
            else if let snapshot { state = snapshot.hardware.modelIdentifier == nil ? .attention : .complete }
            else { state = .pending }
        case .collectSpecs:
            if isCollecting { state = .running }
            else if snapshot == nil { state = .pending }
            else { state = modelSpec == nil ? .attention : .complete }
        case .diagnostics:
            if isCollecting || isBenchmarking { state = .running }
            else { state = results.values.contains { $0.source == .automatic } ? .complete : .pending }
        case .physicalTests:
            let total = applicableManualTests.count
            let pending = pendingManualTests.count
            if total > 0 && pending == 0 { state = .complete }
            else { state = pending < total ? .partial : .pending }
        case .security:
            let security = checks(in: [.security])
            if security.isEmpty { state = .pending }
            else { state = security.contains { $0.isCritical && $0.status != .pass } ? .attention : .complete }
        case .report:
            state = lastExportDate == nil ? .pending : .complete
        }
        return state == .pending && skippedGuidedSteps.contains(step) ? .skipped : state
    }
}
