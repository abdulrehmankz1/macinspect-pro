import Foundation

/// Interprets benchmark runs with conservative, approximate per-family expectations.
public enum BenchmarkEvaluator {
    public static func evaluate(_ results: [BenchmarkResult], hardware: HardwareInfo, spec: MacModelSpec?) -> [CheckResult] {
        var latest: [BenchmarkKind: BenchmarkResult] = [:]
        for result in results where latest[result.kind].map({ $0.timestamp <= result.timestamp }) ?? true {
            latest[result.kind] = result
        }
        let tier = PerformanceTier(hardware: hardware, spec: spec)
        let context = Context(tier: tier, hardware: hardware, spec: spec, all: latest,
                              anySimulated: results.contains { $0.isSimulated })
        return BenchmarkKind.allCases.map { evaluate($0, result: latest[$0], context: context) }
    }

    // MARK: Reference data

    /// Coarse performance class; references are deliberately conservative.
    enum PerformanceTier: String, Sendable {
        case intelLegacy = "Intel (pre-T2)"
        case intelT2 = "Intel (T2)"
        case appleBase = "Apple M-series"
        case applePro = "Apple M-series Pro"
        case appleMax = "Apple M-series Max"
        case unknown = "Unknown"

        init(hardware: HardwareInfo, spec: MacModelSpec?) {
            let chip = MacCatalog.normalizedChipFamily(hardware.chipName)
                ?? spec.flatMap { MacCatalog.chipFamilies(of: $0).count == 1 ? MacCatalog.normalizedChipFamily($0.chipFamily) : nil }
            if let chip {
                if chip.contains("Max") { self = .appleMax } else if chip.contains("Pro") { self = .applePro } else { self = .appleBase }
            } else if hardware.isAppleSilicon || spec?.isAppleSilicon == true {
                self = .appleBase
            } else if let spec {
                self = spec.supportsActivationLock ? .intelT2 : .intelLegacy
            } else {
                self = .unknown
            }
        }

        /// Typical sequential read/write in MB/s and single-thread copy bandwidth in GB/s (read+write counted).
        var typical: (read: Double, write: Double, memory: Double)? {
            switch self {
            case .intelLegacy: return (read: 1200, write: 700, memory: 12)
            case .intelT2: return (read: 1800, write: 1000, memory: 15)
            case .appleBase: return (read: 2000, write: 1500, memory: 50)
            case .applePro: return (read: 4000, write: 3500, memory: 70)
            case .appleMax: return (read: 4000, write: 3500, memory: 80)
            case .unknown: return nil
            }
        }
    }

    static let referenceFraction = 0.25
    static let variationLimit = 0.25
    static let dropLimit = 0.25
    static let scalingFraction = 0.40

    static let referenceLimitation = "Reference values are approximate per chip family, set conservatively; only results far below them are flagged."
    static let correctnessMarkers = ["mismatch", "incorrect", "correctness fail", "correctness check failed", "verification failed", "validation failed", "wrong result"]

    struct Context: Sendable {
        let tier: PerformanceTier
        let hardware: HardwareInfo
        let spec: MacModelSpec?
        let all: [BenchmarkKind: BenchmarkResult]
        let anySimulated: Bool

        var isFanless: Bool { spec?.hasFans == false }
        var cpuCores: Int? {
            if let physical = hardware.cpuPhysicalCores { return physical }
            if let p = hardware.performanceCores, let e = hardware.efficiencyCores { return p + e }
            return nil
        }
    }

    // MARK: Evaluation

    static func evaluate(_ kind: BenchmarkKind, result: BenchmarkResult?, context: Context) -> CheckResult {
        let id = "performance.\(kind.rawValue)"
        guard let result else {
            return EvalResultFactory(isSimulated: context.anySimulated, timestamp: Date(), source: .benchmark)
                .make(id, .performance, kind.title, .notTested, "Not run yet.")
        }
        let factory = EvalResultFactory(isSimulated: result.isSimulated, timestamp: result.timestamp, source: .benchmark)
        var evidence = [Evidence("Result", "\(EvalFormat.number(result.value)) \(result.unit)"),
                        Evidence("Duration", "\(EvalFormat.number(result.durationSeconds)) s"),
                        Evidence("Thermal state", "\(result.thermalStart.rawValue) → \(result.thermalEnd.rawValue)"),
                        Evidence("Performance class", context.tier.rawValue)]
        evidence += result.notes.map { Evidence("Note", $0) }
        var limitations: [String] = []
        guard result.value.isFinite, result.value > 0 else {
            return factory.make(id, .performance, kind.title, .warning, "The run produced no valid measurement.",
                                evidence: evidence, recommendation: "Re-run the benchmark with other apps closed.")
        }
        if kind == .gpuMetal, let failure = correctnessFailure(result.notes) {
            return factory.make(id, .performance, kind.title, .fail,
                                "GPU compute returned incorrect results — possible GPU or memory fault.",
                                evidence: evidence + [Evidence("Failure", failure)],
                                recommendation: "Re-run once; repeated incorrect results indicate a hardware fault.")
        }
        var warnings: [String] = []
        if result.thermalEnd == .serious || result.thermalEnd == .critical {
            warnings.append("thermal pressure reached \(result.thermalEnd.rawValue) during the run")
        }
        if kind != .diskRead && kind != .diskWrite {
            warnings += stabilityWarnings(result, context: context, evidence: &evidence, limitations: &limitations)
        }
        switch kind {
        case .diskRead, .diskWrite, .memoryBandwidth:
            if let warning = referenceWarning(kind, result: result, context: context, evidence: &evidence, limitations: &limitations) {
                warnings.append(warning)
            }
        case .cpuMultiCore:
            if let warning = scalingWarning(result, context: context, evidence: &evidence, limitations: &limitations) {
                warnings.append(warning)
            }
            limitations.append("Score is specific to this app's workload; no absolute cross-app reference is applied.")
        case .cpuSingleCore, .gpuMetal:
            limitations.append("Score is specific to this app's workload; no absolute cross-app reference is applied.")
        case .stability:
            if result.unit.contains("%"), result.value < (1 - dropLimit) * 100 {
                warnings.append("only \(EvalFormat.number(result.value, decimals: 0))% of initial throughput sustained")
            }
        }
        if !warnings.isEmpty {
            if context.isFanless && warnings.contains(where: { $0.contains("throttl") || $0.contains("sustained") || $0.contains("thermal") }) {
                limitations.append("This is a fanless MacBook Air: some throttling under sustained load is normal-ish for the design.")
            }
            return factory.make(id, .performance, kind.title, .warning, "Completed with concerns: " + warnings.joined(separator: "; ") + ".",
                                evidence: evidence, limitations: limitations,
                                recommendation: "Close other apps, let the Mac cool, and re-run before drawing conclusions.")
        }
        return factory.make(id, .performance, kind.title, .pass, "Completed with plausible, stable results.",
                            evidence: evidence, limitations: limitations)
    }

    static func correctnessFailure(_ notes: [String]) -> String? {
        notes.first { note in
            let lower = note.lowercased()
            return correctnessMarkers.contains { lower.contains($0) }
        }
    }

    static func stabilityWarnings(
        _ result: BenchmarkResult, context: Context, evidence: inout [Evidence], limitations: inout [String]
    ) -> [String] {
        let samples = result.samples.filter { $0.isFinite }
        guard samples.count >= 3 else {
            if result.kind == .stability || result.kind == .cpuMultiCore {
                limitations.append("Too few samples to judge stability.")
            }
            return []
        }
        var warnings: [String] = []
        if let variation = EvalStats.coefficientOfVariation(samples) {
            evidence.append(Evidence("Sample variation (CV)", EvalFormat.percent(variation * 100)))
            if variation > variationLimit { warnings.append("results varied by \(EvalFormat.percent(variation * 100)) (unstable)") }
        }
        if let drop = EvalStats.lastThirdDrop(samples) {
            evidence.append(Evidence("Last third vs first third", "\(EvalFormat.percent(-drop * 100))"))
            if drop > dropLimit { warnings.append("throughput fell \(EvalFormat.percent(drop * 100)) by the end (thermal throttling)") }
        }
        return warnings
    }

    /// Normalises throughput units to MB/s.
    static func megabytesPerSecond(_ value: Double, unit: String) -> Double? {
        switch unit.trimmingCharacters(in: .whitespaces).lowercased() {
        case "mb/s": return value
        case "gb/s": return value * 1000
        case "mib/s": return value * 1.048_576
        case "gib/s": return value * 1_073.741_824
        default: return nil
        }
    }

    static func referenceWarning(
        _ kind: BenchmarkKind, result: BenchmarkResult, context: Context, evidence: inout [Evidence], limitations: inout [String]
    ) -> String? {
        guard let typical = context.tier.typical, let measured = megabytesPerSecond(result.value, unit: result.unit) else {
            limitations.append("No reference available for this Mac or unit; result shown for information only.")
            return nil
        }
        limitations.append(referenceLimitation)
        let expectedMBps: Double
        switch kind {
        case .diskRead: expectedMBps = typical.read
        case .diskWrite: expectedMBps = typical.write
        default: expectedMBps = typical.memory * 1000
        }
        let floor = expectedMBps * referenceFraction
        let isDisk = kind != .memoryBandwidth
        let display: (Double) -> String = { isDisk ? "\(EvalFormat.number($0, decimals: 0)) MB/s" : "\(EvalFormat.number($0 / 1000)) GB/s" }
        evidence.append(Evidence("Typical for \(context.tier.rawValue)", "≈ \(display(expectedMBps))"))
        if isDisk {
            limitations.append("Low free space, FileVault, background indexing and small (256 GB) drives all reduce SSD throughput.")
        }
        guard measured < floor else { return nil }
        return "\(display(measured)) is below 25% of the typical \(display(expectedMBps))"
    }

    static func scalingWarning(
        _ result: BenchmarkResult, context: Context, evidence: inout [Evidence], limitations: inout [String]
    ) -> String? {
        guard let single = context.all[.cpuSingleCore], single.unit == result.unit, single.value > 0, let cores = context.cpuCores, cores > 1 else {
            limitations.append("Multi-core scaling not checked (single-core result or core count unavailable).")
            return nil
        }
        let ratio = result.value / single.value
        evidence.append(Evidence("Multi/single-core ratio", "\(EvalFormat.number(ratio, decimals: 2))× across \(cores) cores"))
        limitations.append("Efficiency cores and Hyper-Threading make perfect scaling impossible; only very poor scaling is flagged.")
        guard ratio < Double(cores) * scalingFraction else { return nil }
        return "multi-core is only \(EvalFormat.number(ratio, decimals: 1))× single-core on \(cores) cores (cores may be disabled or throttled)"
    }
}
