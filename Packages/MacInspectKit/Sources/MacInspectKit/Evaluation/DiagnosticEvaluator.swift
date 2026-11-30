import Foundation

/// Turns a raw `SystemSnapshot` into automatic check results. Pure and deterministic.
public enum DiagnosticEvaluator {
    public static func evaluate(_ snapshot: SystemSnapshot, spec: MacModelSpec?) -> [CheckResult] {
        let factory = EvalResultFactory(isSimulated: snapshot.isSimulated, timestamp: snapshot.collectedAt, source: .automatic)
        var results: [CheckResult] = []
        results += hardwareChecks(snapshot.hardware, spec: spec, factory: factory)
        results += batteryChecks(snapshot, spec: spec, factory: factory)
        results += storageChecks(snapshot.storage, spec: spec, factory: factory)
        results.append(displayCheck(snapshot.displays, factory: factory))
        results += connectivityChecks(snapshot, spec: spec, factory: factory)
        results += thermalChecks(snapshot.thermal, hardware: snapshot.hardware, spec: spec, factory: factory)
        results += securityChecks(snapshot.security, hardware: snapshot.hardware, spec: spec, factory: factory)
        results += audioVideoChecks(snapshot.audioVideo, factory: factory)
        return results
    }

    static let noCatalogLimitation = "This model is not in the built-in catalog (MacBook Air/Pro 2017–2024), so values cannot be verified against factory configurations."

    static func isMacBook(_ hardware: HardwareInfo, spec: MacModelSpec?) -> Bool {
        if spec != nil { return true }
        if let name = hardware.modelName, name.localizedCaseInsensitiveContains("MacBook") { return true }
        if let id = hardware.modelIdentifier, id.hasPrefix("MacBook") { return true }
        return false
    }

    // MARK: Hardware

    static func hardwareChecks(_ hw: HardwareInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> [CheckResult] {
        [identityCheck(hw, spec: spec, factory: factory), cpuCoreCheck(hw, spec: spec, factory: factory),
         gpuCoreCheck(hw, spec: spec, factory: factory), specMatchCheck(hw, spec: spec, factory: factory),
         memoryCheck(hw, spec: spec, factory: factory)]
    }

    static func identityCheck(_ hw: HardwareInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> CheckResult {
        let osText: String = [hw.osVersion, hw.osBuild.map { "(\($0))" }].compactMap { $0 }.joined(separator: " ")
        var evidence: [Evidence] = [
            Evidence("Model identifier", hw.modelIdentifier ?? "Not available"),
            Evidence("Model name", hw.modelName ?? "Not available"),
            Evidence("Chip / CPU", hw.chipName ?? hw.cpuBrand ?? "Not available"),
            Evidence("Serial number", hw.serialNumber ?? "Not available", isSensitive: hw.serialNumber != nil),
            Evidence("macOS", osText.evalNonEmpty ?? "Not available")
        ]
        if let number = hw.modelNumber { evidence.append(Evidence("Model number", number)) }
        if let firmware = hw.firmwareVersion { evidence.append(Evidence("Firmware", firmware)) }
        if let spec {
            evidence.append(Evidence("Catalog match", spec.marketingName))
            evidence += spec.knownIssues.map { Evidence("Known model issue", $0) }
        }
        let limitations = ["Software reads identifiers from firmware; it cannot detect replaced or non-genuine parts."]
        let title = "Model Identity"
        guard let id = hw.modelIdentifier else {
            if let spec {
                return factory.make("hardware.identity", .hardware, title, .warning,
                                    "Model identifier unavailable; matched \(spec.marketingName) from chip and core counts only.",
                                    evidence: evidence, limitations: limitations,
                                    recommendation: "Confirm the model in Apple menu > About This Mac and on the underside label.")
            }
            return factory.make("hardware.identity", .hardware, title, .unknown,
                                "The model identifier could not be read.", evidence: evidence, limitations: limitations)
        }
        guard let spec else {
            return factory.make("hardware.identity", .hardware, title, .warning,
                                "\(id) is not in the catalog — cannot verify against catalog.",
                                evidence: evidence, limitations: limitations + [noCatalogLimitation])
        }
        return factory.make("hardware.identity", .hardware, title, .pass,
                            "Identified as \(spec.marketingName) (\(id)).", evidence: evidence,
                            limitations: limitations,
                            recommendation: spec.knownIssues.isEmpty ? nil : "Inspect this model's known issues listed in the evidence.")
    }

    struct ReportedCores {
        let cpu: Int?
        let performance: Int?
        let efficiency: Int?
        let gpu: Int?

        init(_ hw: HardwareInfo) {
            performance = hw.performanceCores
            efficiency = hw.efficiencyCores
            gpu = hw.gpuCoreCount
            if let physical = hw.cpuPhysicalCores {
                cpu = physical
            } else if let p = hw.performanceCores, let e = hw.efficiencyCores {
                cpu = p + e
            } else {
                cpu = nil
            }
        }

        var evidence: [Evidence] {
            var items = [Evidence("CPU cores", cpu.map { String($0) } ?? "Not available")]
            if performance != nil || efficiency != nil {
                items.append(Evidence("Performance / efficiency cores",
                                      "\(performance.map { String($0) } ?? "?") P + \(efficiency.map { String($0) } ?? "?") E"))
            }
            items.append(Evidence("GPU cores", gpu.map { String($0) } ?? "Not available"))
            return items
        }
    }

    static func describe(_ config: MacModelSpec.CoreConfiguration) -> String {
        var text = "\(config.cpuCores)-core CPU"
        if let p = config.performanceCores, let e = config.efficiencyCores { text += " (\(p)P+\(e)E)" }
        if let gpu = config.gpuCores { text += ", \(gpu)-core GPU" }
        return text
    }

    static let mismatchSummary = "Reported configuration doesn't exist for this model — possible logic board swap or misreported listing."

    static func cpuCoreCheck(_ hw: HardwareInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> CheckResult {
        let reported = ReportedCores(hw)
        let title = "CPU Cores"
        guard let cpu = reported.cpu else {
            return factory.make("hardware.cpuCores", .hardware, title, .unknown, "CPU core counts could not be read.",
                                evidence: reported.evidence)
        }
        guard let spec else {
            return factory.make("hardware.cpuCores", .hardware, title, .warning,
                                "\(cpu)-core CPU reported; cannot verify against catalog.",
                                evidence: reported.evidence, limitations: [noCatalogLimitation])
        }
        let valid = spec.coreConfigurations.contains {
            MacCatalog.matches($0, cpu: cpu, performance: reported.performance, efficiency: reported.efficiency, gpu: nil)
        }
        var evidence = reported.evidence
        evidence.append(Evidence("Valid CPU options", Array(Set(spec.coreConfigurations.map(describeCPU))).sorted().joined(separator: "; ")))
        var limitations: [String] = []
        if spec.isAppleSilicon && (reported.performance == nil || reported.efficiency == nil) {
            limitations.append("Performance/efficiency split not reported; only the total core count was compared.")
        }
        if valid {
            return factory.make("hardware.cpuCores", .hardware, title, .pass,
                                "\(cpu)-core CPU matches a factory option for \(spec.marketingName).",
                                evidence: evidence, limitations: limitations)
        }
        return factory.make("hardware.cpuCores", .hardware, title, .fail, mismatchSummary, evidence: evidence,
                            limitations: limitations, recommendation: "Ask the seller for the original configuration and repair history.")
    }

    private static func describeCPU(_ config: MacModelSpec.CoreConfiguration) -> String {
        if let p = config.performanceCores, let e = config.efficiencyCores { return "\(config.cpuCores) (\(p)P+\(e)E)" }
        return "\(config.cpuCores)"
    }

    static func gpuCoreCheck(_ hw: HardwareInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> CheckResult {
        let title = "GPU Cores"
        let isAppleSilicon = spec?.isAppleSilicon ?? hw.isAppleSilicon
        var evidence = [Evidence("GPU", hw.gpuName ?? "Not available"),
                        Evidence("GPU cores", hw.gpuCoreCount.map { String($0) } ?? "Not available")]
        guard isAppleSilicon else {
            return factory.make("hardware.gpuCores", .hardware, title, .notSupported,
                                "Intel Macs do not report GPU core counts.", evidence: evidence)
        }
        guard let gpu = hw.gpuCoreCount else {
            return factory.make("hardware.gpuCores", .hardware, title, .unknown, "GPU core count could not be read on this Apple silicon Mac.",
                                evidence: evidence)
        }
        guard let spec else {
            return factory.make("hardware.gpuCores", .hardware, title, .warning,
                                "\(gpu)-core GPU reported; cannot verify against catalog.", evidence: evidence,
                                limitations: [noCatalogLimitation])
        }
        let options = Array(Set(spec.coreConfigurations.compactMap(\.gpuCores))).sorted()
        evidence.append(Evidence("Valid GPU options", EvalFormat.list(options)))
        if options.contains(gpu) {
            return factory.make("hardware.gpuCores", .hardware, title, .pass,
                                "\(gpu)-core GPU matches a factory option.", evidence: evidence)
        }
        return factory.make("hardware.gpuCores", .hardware, title, .fail, mismatchSummary, evidence: evidence,
                            recommendation: "Ask the seller for the original configuration and repair history.")
    }

    static func specMatchCheck(_ hw: HardwareInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> CheckResult {
        let reported = ReportedCores(hw)
        let title = "Configuration vs Catalog"
        guard reported.cpu != nil || reported.gpu != nil else {
            return factory.make("hardware.specMatch", .hardware, title, .unknown, "Core counts could not be read, so the configuration cannot be compared.",
                                evidence: reported.evidence)
        }
        guard let spec else {
            return factory.make("hardware.specMatch", .hardware, title, .warning,
                                "Model not in catalog — cannot verify against catalog.", evidence: reported.evidence,
                                limitations: [noCatalogLimitation])
        }
        var evidence = reported.evidence
        evidence.append(Evidence("Factory configurations", spec.coreConfigurations.map(describe).joined(separator: "; ")))
        var limitations: [String] = []
        if reported.cpu == nil { limitations.append("CPU core count not reported; not compared.") }
        if spec.isAppleSilicon && reported.gpu == nil { limitations.append("GPU core count not reported; not compared.") }
        if spec.isAppleSilicon && (reported.performance == nil || reported.efficiency == nil) {
            limitations.append("Performance/efficiency split not reported; not compared.")
        }
        let match = spec.coreConfigurations.first {
            MacCatalog.matches($0, cpu: reported.cpu, performance: reported.performance,
                               efficiency: reported.efficiency, gpu: reported.gpu)
        }
        if let match {
            return factory.make("hardware.specMatch", .hardware, title, .pass,
                                "Matches the factory configuration \(describe(match)).", evidence: evidence,
                                limitations: limitations)
        }
        return factory.make("hardware.specMatch", .hardware, title, .fail, mismatchSummary, evidence: evidence,
                            limitations: limitations,
                            recommendation: "Do not rely on the listing; ask for proof of the original configuration.")
    }

    static func memoryCheck(_ hw: HardwareInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> CheckResult {
        let title = "Memory"
        guard let bytes = hw.memoryBytes, bytes > 0 else {
            return factory.make("hardware.memory", .hardware, title, .unknown, "Installed memory could not be read.")
        }
        let gigabytes = Int((Double(bytes) / 1_073_741_824).rounded())
        var evidence = [Evidence("Installed memory", "\(gigabytes) GB")]
        if let type = hw.memoryType { evidence.append(Evidence("Memory type", type)) }
        let limitations = ["Capacity only; memory cell errors need a dedicated boot-time memory test."]
        guard let spec else {
            return factory.make("hardware.memory", .hardware, title, .warning,
                                "\(gigabytes) GB installed; cannot verify against catalog.", evidence: evidence,
                                limitations: limitations + [noCatalogLimitation])
        }
        evidence.append(Evidence("Factory options", spec.memoryOptionsGB.map { "\($0) GB" }.joined(separator: ", ")))
        if spec.memoryOptionsGB.contains(gigabytes) {
            return factory.make("hardware.memory", .hardware, title, .pass,
                                "\(gigabytes) GB matches a factory option.", evidence: evidence, limitations: limitations)
        }
        return factory.make("hardware.memory", .hardware, title, .warning,
                            "\(gigabytes) GB is not a factory option for this model.", evidence: evidence,
                            limitations: limitations, recommendation: "Compare with the listing; memory is soldered on these models.")
    }
}

private extension String {
    var evalNonEmpty: String? { isEmpty ? nil : self }
}
