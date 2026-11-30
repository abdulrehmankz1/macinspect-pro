import Foundation

/// Renderer-neutral report structure shared by the PDF generator and the plain-text builder.
struct ReportSection: Sendable {
    var title: String
    var blocks: [ReportBlock]
}

struct ReportKeyValue: Sendable {
    var key: String
    var value: String
}

struct ReportStatusRow: Sendable {
    var status: TestStatus
    var title: String
    var details: [String]
}

enum ReportBlock: Sendable {
    case paragraph(String)
    case note(String)
    case keyValues([ReportKeyValue])
    case bullets([String])
    case statusRows([ReportStatusRow])
    case table(headers: [String], rows: [[String]])
}

enum ReportContent {
    static let disclaimer = [
        "Software cannot detect every defect. Repairs, non-genuine parts, liquid damage, hinge wear and intermittent faults may not be visible to any diagnostic tool.",
        "Activation Lock and MDM indicators are local readings. Software cannot prove that a Mac is permanently released from an Apple Account or from Apple Business/School Manager.",
        "Benchmark results vary with temperature, power source, background activity and macOS version; compare them with the same model under similar conditions.",
        "Manual results reflect the inspector's own observations at the time of the inspection.",
        "This report is informational and is not a warranty, certification or guarantee of condition."
    ]

    static let ownershipVerification = [
        "Ask the seller to sign out of iCloud and remove the Mac from their Apple Account (Find My / Devices) while you watch.",
        "Erase the Mac (System Settings > General > Transfer or Reset > Erase All Content and Settings, or erase from Recovery).",
        "Complete Setup Assistant while connected to the internet. If an Activation Lock screen appears, the Mac is still locked to someone else.",
        "If a Remote Management screen appears during setup, the Mac is still assigned to an organization; do not buy until it is released."
    ]

    static let statusLegendTitle = "Status key"
    static let gradeExplanationTitle = "How the grade works"

    static let gradeExplanation = [
        "The grade starts from the informational score: 90–100 A+, 80–89 A, 70–79 B, 60–69 C, 50–59 D, below 50 F.",
        "Any failed critical check (Activation Lock on, MDM or DEP enrollment, a failing SSD) makes the grade F.",
        "If ownership couldn't be confirmed, or fewer than 90% of the applicable checks were completed, the grade is Incomplete instead of a letter.",
        "The recommendation caps the grade: DO NOT BUY YET allows at most D, NEGOTIATE PRICE at most B, BUY AFTER VERIFICATION at most A; only GOOD TO CONSIDER can reach A+.",
        "A grade is a summary of what software and your hands-on checks found, not a guarantee."
    ]

    static func gradeLine(_ assessment: PurchaseAssessment) -> String {
        "Grade: \(assessment.grade.label)"
    }

    static func statusMeaning(_ status: TestStatus) -> String {
        switch status {
        case .pass: "The check ran and the result is within expected limits."
        case .warning: "The check ran and found wear or a concern worth reviewing."
        case .fail: "The check ran and found a defect or a disqualifying condition."
        case .unknown: "Could not be read on this Mac; verify it by hand. Never counted as a pass."
        case .notTested: "Not run, or skipped by the inspector."
        case .notSupported: "The feature is not present on this model or macOS version."
        }
    }

    static var statusLegend: [ReportStatusRow] {
        TestStatus.allCases.map { ReportStatusRow(status: $0, title: statusMeaning($0), details: []) }
    }

    static func headerFacts(_ report: InspectionReport) -> [ReportKeyValue] {
        var facts = [
            ReportKeyValue(key: "Inspection date", value: dateText(report.inspectionDate)),
            ReportKeyValue(key: "Model", value: modelName(report))
        ]
        if let inspector = report.inspectorName, !inspector.isEmpty {
            facts.append(ReportKeyValue(key: "Inspector", value: inspector))
        }
        facts.append(ReportKeyValue(key: "Serial number", value: Redaction.apply(report.snapshot.hardware.serialNumber, privacy: report.serialPrivacy)))
        facts.append(ReportKeyValue(key: "App version", value: "MacInspect Pro \(report.appVersion)"))
        return facts
    }

    static func sections(_ report: InspectionReport) -> [ReportSection] {
        [
            specifications(report), recommendation(report), conditions(report),
            issueSection("Critical Issues", report.assessment.criticalIssues, empty: "No critical issues were found.", report: report),
            issueSection("Failures", report.assessment.failures, empty: "No failed checks.", report: report),
            issueSection("Warnings", report.assessment.warnings, empty: "No warnings.", report: report),
            outstanding(report), battery(report), storage(report), performance(report), security(report),
            manual(report), appendix(report), limitations()
        ]
    }

    // MARK: - Sections

    static func specifications(_ report: InspectionReport) -> ReportSection {
        let hardware = report.snapshot.hardware
        var rows = [
            ReportKeyValue(key: "Model", value: modelName(report)),
            ReportKeyValue(key: "Model identifier", value: text(hardware.modelIdentifier)),
            ReportKeyValue(key: "Model number", value: text(hardware.modelNumber)),
            ReportKeyValue(key: "Chip / CPU", value: text(hardware.chipName ?? hardware.cpuBrand)),
            ReportKeyValue(key: "Core configuration", value: coreConfiguration(hardware)),
            ReportKeyValue(key: "Graphics", value: text(hardware.gpuName)),
            ReportKeyValue(key: "Memory", value: memoryText(hardware)),
            ReportKeyValue(key: "Storage", value: storageText(report.snapshot.storage)),
            ReportKeyValue(key: "macOS", value: osText(hardware)),
            ReportKeyValue(key: "Firmware", value: text(hardware.firmwareVersion)),
            ReportKeyValue(key: "Serial number", value: Redaction.apply(hardware.serialNumber, privacy: report.serialPrivacy))
        ]
        if let builtIn = report.snapshot.displays.first(where: { $0.isBuiltIn }) {
            rows.append(ReportKeyValue(key: "Built-in display", value: displayText(builtIn)))
        }
        var blocks: [ReportBlock] = [.keyValues(rows)]
        if let spec = report.modelSpec {
            blocks.append(.note("Catalog match: \(spec.marketingName) (\(spec.year)), \(spec.chipFamily)."))
            if !spec.knownIssues.isEmpty {
                blocks.append(.paragraph("Known model issues worth inspecting:"))
                blocks.append(.bullets(spec.knownIssues))
            }
        } else {
            blocks.append(.note("This model was not matched in the built-in catalog; specifications are shown as reported by macOS."))
        }
        return ReportSection(title: "Specifications", blocks: blocks)
    }

    static func recommendation(_ report: InspectionReport) -> ReportSection {
        let assessment = report.assessment
        var blocks: [ReportBlock] = [.paragraph("\(gradeLine(assessment)) · Recommendation: \(assessment.recommendation.label)")]
        if !assessment.buyerVerdict.isEmpty { blocks.append(.paragraph(assessment.buyerVerdict)) }
        if !assessment.gradeCapReasons.isEmpty { blocks.append(.bullets(assessment.gradeCapReasons)) }
        blocks.append(.note("Informational score: \(assessment.score)/100. The recommendation is rule-based and is never derived from this score alone; the grade starts from the score and is capped by the rules in \"How the grade works\"."))
        if !assessment.rationale.isEmpty { blocks.append(.bullets(assessment.rationale)) }
        blocks.append(.keyValues([
            ReportKeyValue(key: "Ownership & management (local indicators)", value: ownershipIndicatorText(assessment.securityVerified))
        ]))
        if assessment.basedOnSimulatedData {
            blocks.append(.note("SIMULATED DATA: this assessment was produced from a demo profile, not from a real Mac."))
        }
        return ReportSection(title: "Purchase Recommendation", blocks: blocks)
    }

    static func conditions(_ report: InspectionReport) -> ReportSection {
        let rows = report.assessment.conditions.map { condition in
            ReportStatusRow(
                status: condition.status,
                title: "\(condition.area.title) (\(condition.completedChecks)/\(condition.totalChecks) checks)",
                details: [condition.headline]
            )
        }
        return ReportSection(title: "Condition by Area", blocks: rows.isEmpty ? [ReportBlock.paragraph("No area summaries available.")] : [ReportBlock.statusRows(rows)])
    }

    static func issueSection(_ title: String, _ results: [CheckResult], empty: String, report: InspectionReport) -> ReportSection {
        guard !results.isEmpty else { return ReportSection(title: title, blocks: [.paragraph(empty)]) }
        let rows = results.map { result in
            var details = ["\(result.area.title): \(result.summary)"]
            if let advice = result.recommendation { details.append("Recommendation: \(advice)") }
            return ReportStatusRow(status: result.status, title: result.title, details: details)
        }
        return ReportSection(title: title, blocks: [.statusRows(rows)])
    }

    static func outstanding(_ report: InspectionReport) -> ReportSection {
        let items = report.assessment.outstandingChecks
        return ReportSection(
            title: "Outstanding Checks",
            blocks: items.isEmpty ? [ReportBlock.paragraph("All applicable checks were completed or read.")] : [.bullets(items)]
        )
    }

    static func battery(_ report: InspectionReport) -> ReportSection {
        let battery = report.snapshot.battery
        guard battery.isPresent else {
            return ReportSection(title: "Battery", blocks: [ReportBlock.paragraph("No battery information was reported.")] + resultBlocks(report, area: .battery))
        }
        var health = "Not available"
        if let maximum = battery.maxCapacitymAh, let design = battery.designCapacitymAh, design > 0,
           let ratio = ProfilerValue.clampedInt(Double(maximum) / Double(design) * 100, to: 0...200) {
            health = "\(ratio)% (\(maximum) of \(design) mAh)"
        }
        let rows = [
            ReportKeyValue(key: "Condition", value: text(battery.condition)),
            ReportKeyValue(key: "Cycle count", value: text(battery.cycleCount)),
            ReportKeyValue(key: "macOS maximum capacity", value: battery.reportedMaxCapacityPercent.map { "\($0)%" } ?? "Not available"),
            ReportKeyValue(key: "Measured capacity vs design", value: health),
            ReportKeyValue(key: "Current charge", value: battery.currentChargePercent.map { "\($0)%" } ?? "Not available"),
            ReportKeyValue(key: "Charging", value: yesNo(battery.isCharging)),
            ReportKeyValue(key: "Power adapter", value: adapterText(battery)),
            ReportKeyValue(key: "Temperature", value: battery.temperatureCelsius.map { String(format: "%.1f °C", $0) } ?? "Not available")
        ]
        return ReportSection(title: "Battery", blocks: [ReportBlock.keyValues(rows)] + resultBlocks(report, area: .battery))
    }

    static func storage(_ report: InspectionReport) -> ReportSection {
        let storage = report.snapshot.storage
        var blocks: [ReportBlock] = []
        for device in storage.devices {
            var rows = [
                ReportKeyValue(key: "Device", value: device.model ?? device.name),
                ReportKeyValue(key: "Capacity", value: device.capacityBytes.map(bytes) ?? "Not available"),
                ReportKeyValue(key: "SMART status", value: text(device.smartStatus)),
                ReportKeyValue(key: "TRIM", value: yesNo(device.trimSupported))
            ]
            if let smart = device.smart {
                rows.append(ReportKeyValue(key: "Wear (percentage used)", value: smart.percentageUsed.map { "\($0)%" } ?? "Not available"))
                rows.append(ReportKeyValue(key: "Available spare", value: smart.availableSparePercent.map { "\($0)%" } ?? "Not available"))
                rows.append(ReportKeyValue(key: "Media errors", value: text(smart.mediaErrors)))
                rows.append(ReportKeyValue(key: "Data written", value: smart.dataWrittenBytes.map(bytes) ?? "Not available"))
                rows.append(ReportKeyValue(key: "Power-on hours", value: text(smart.powerOnHours)))
                rows.append(ReportKeyValue(key: "Unsafe shutdowns", value: text(smart.unsafeShutdowns)))
                rows.append(ReportKeyValue(key: "SMART source", value: smart.source))
            }
            blocks.append(.keyValues(rows))
        }
        if let volume = storage.bootVolume {
            blocks.append(.keyValues([ReportKeyValue(key: "Boot volume", value: "\(volume.name): \(bytes(volume.availableBytes)) free of \(bytes(volume.totalBytes))")]))
        }
        if !storage.smartctlAvailable {
            blocks.append(.note("Detailed NVMe SMART data is not exposed by macOS; only the overall status is shown unless smartctl is installed."))
        }
        if blocks.isEmpty { blocks.append(.paragraph("No storage information was reported.")) }
        let disk = report.benchmarks.filter { $0.kind == .diskWrite || $0.kind == .diskRead }
        if !disk.isEmpty { blocks.append(benchmarkTable(disk)) }
        return ReportSection(title: "SSD", blocks: blocks + resultBlocks(report, area: .storage))
    }

    static func performance(_ report: InspectionReport) -> ReportSection {
        var blocks: [ReportBlock] = []
        if report.benchmarks.isEmpty {
            blocks.append(.paragraph("No benchmarks were run."))
        } else {
            blocks.append(benchmarkTable(report.benchmarks))
            let gpuNotes = report.benchmarks.first(where: { $0.kind == .gpuMetal })?.notes.filter { $0.hasPrefix("Metal correctness") } ?? []
            if !gpuNotes.isEmpty { blocks.append(.bullets(gpuNotes)) }
        }
        let thermal = report.snapshot.thermal
        var thermalRows = [ReportKeyValue(key: "Thermal state at collection", value: thermal.thermalState.rawValue.capitalized)]
        if thermal.fanReadingSupported {
            let fans = thermal.fans.map { fan in
                "Fan \(fan.index + 1): " + (ProfilerValue.clampedInt(fan.currentRPM, to: 0...20_000).map { "\($0) RPM" } ?? "Not available")
            }
            thermalRows.append(ReportKeyValue(key: "Fans", value: fans.isEmpty ? "Fanless design" : fans.joined(separator: ", ")))
        }
        if let limit = thermal.cpuSpeedLimitPercent {
            thermalRows.append(ReportKeyValue(key: "CPU speed limit", value: "\(limit)%"))
        }
        blocks.append(.keyValues(thermalRows))
        return ReportSection(title: "Performance", blocks: blocks + resultBlocks(report, area: .performance) + resultBlocks(report, area: .thermal))
    }

    static func security(_ report: InspectionReport) -> ReportSection {
        let security = report.snapshot.security
        var rows = [
            ReportKeyValue(key: "Activation Lock", value: activationLockText(security)),
            ReportKeyValue(key: "MDM enrollment", value: yesNo(security.mdmEnrolled)),
            ReportKeyValue(key: "Automated Device Enrollment (DEP)", value: yesNo(security.depEnrolled)),
            ReportKeyValue(key: "Configuration profiles", value: text(security.configurationProfileCount)),
            ReportKeyValue(key: "Remote Management", value: onOff(security.remoteManagementEnabled)),
            ReportKeyValue(key: "Remote Login (SSH)", value: onOff(security.remoteLoginEnabled)),
            ReportKeyValue(key: "Screen Sharing", value: onOff(security.screenSharingEnabled)),
            ReportKeyValue(key: "System Integrity Protection", value: onOff(security.sipEnabled)),
            ReportKeyValue(key: "Gatekeeper", value: onOff(security.gatekeeperEnabled)),
            ReportKeyValue(key: "FileVault", value: onOff(security.fileVaultEnabled)),
            ReportKeyValue(key: "Secure Boot", value: text(security.secureBootPolicy))
        ]
        if !security.profileNames.isEmpty {
            rows.append(ReportKeyValue(key: "Profile names", value: profileNamesText(security.profileNames, privacy: report.serialPrivacy)))
        }
        var blocks: [ReportBlock] = [.keyValues(rows)]
        blocks += resultBlocks(report, area: .security)
        blocks.append(.paragraph("How to verify ownership before paying:"))
        blocks.append(.bullets(ownershipVerification))
        blocks.append(.note("Only the seller removing the Mac from their Apple Account, followed by an erase and an online Setup Assistant, proves the Mac is free of Activation Lock and Remote Management."))
        return ReportSection(title: "Security & Ownership", blocks: blocks)
    }

    static func manual(_ report: InspectionReport) -> ReportSection {
        let manualResults = report.results.filter { $0.source == .manual }
        guard !manualResults.isEmpty else {
            return ReportSection(title: "Manual Inspection Results", blocks: [.paragraph("No manual tests were recorded.")])
        }
        let rows = manualResults.map { result in
            ReportStatusRow(status: result.status, title: "\(result.area.title): \(result.title)",
                            details: [result.summary] + evidenceLines(result, privacy: report.serialPrivacy))
        }
        return ReportSection(title: "Manual Inspection Results", blocks: [.statusRows(rows)])
    }

    static func appendix(_ report: InspectionReport) -> ReportSection {
        var blocks: [ReportBlock] = []
        for area in InspectionArea.allCases {
            let results = report.results.filter { $0.area == area }
            guard !results.isEmpty else { continue }
            blocks.append(.paragraph(area.title))
            blocks.append(.statusRows(results.map { fullRow($0, privacy: report.serialPrivacy) }))
        }
        if blocks.isEmpty { blocks.append(.paragraph("No results recorded.")) }
        return ReportSection(title: "Appendix: Full Results", blocks: blocks)
    }

    static func limitations() -> ReportSection {
        ReportSection(title: "Limitations & Disclaimer", blocks: [
            .bullets(disclaimer), .paragraph(gradeExplanationTitle), .bullets(gradeExplanation),
            .paragraph(statusLegendTitle), .statusRows(statusLegend)
        ])
    }

    // MARK: - Helpers

    static func resultBlocks(_ report: InspectionReport, area: InspectionArea) -> [ReportBlock] {
        let results = report.results.filter { $0.area == area && $0.source != .manual }
        guard !results.isEmpty else { return [] }
        return [.statusRows(results.map { result in
            var details = [result.summary]
            if let advice = result.recommendation { details.append("Recommendation: \(advice)") }
            return ReportStatusRow(status: result.status, title: result.title, details: details)
        })]
    }

    static func fullRow(_ result: CheckResult, privacy: SerialPrivacy) -> ReportStatusRow {
        var details = [result.summary] + evidenceLines(result, privacy: privacy)
        details += result.limitations.map { "Limitation: \($0)" }
        if let advice = result.recommendation { details.append("Recommendation: \(advice)") }
        let source = result.source.rawValue.capitalized + (result.isCritical ? " · critical check" : "")
        return ReportStatusRow(status: result.status, title: "\(result.title) [\(source)]", details: details)
    }

    static func evidenceLines(_ result: CheckResult, privacy: SerialPrivacy) -> [String] {
        result.evidence.map { "\($0.label): \(Redaction.display($0, privacy: privacy))" }
    }

    static func benchmarkTable(_ results: [BenchmarkResult]) -> ReportBlock {
        .table(
            headers: ["Test", "Result", "Duration", "Thermal"],
            rows: results.map { result in
                [
                    result.kind.title,
                    "\(number(result.value)) \(result.unit)",
                    String(format: "%.1f s", result.durationSeconds),
                    result.thermalStart == result.thermalEnd
                        ? result.thermalStart.rawValue.capitalized
                        : "\(result.thermalStart.rawValue.capitalized) → \(result.thermalEnd.rawValue.capitalized)"
                ]
            }
        )
    }

    static func modelName(_ report: InspectionReport) -> String {
        if let spec = report.modelSpec { return spec.marketingName }
        let hardware = report.snapshot.hardware
        return [hardware.modelName, hardware.modelIdentifier.map { "(\($0))" }].compactMap { $0 }.joined(separator: " ").reportNonEmpty ?? "Unknown Mac"
    }

    static func coreConfiguration(_ hardware: HardwareInfo) -> String {
        var parts: [String] = []
        if let performance = hardware.performanceCores, let efficiency = hardware.efficiencyCores {
            parts.append("\(performance + efficiency)-core CPU (\(performance)P + \(efficiency)E)")
        } else if let physical = hardware.cpuPhysicalCores {
            let threads = hardware.cpuLogicalCores.map { " / \($0) threads" } ?? ""
            parts.append("\(physical)-core CPU\(threads)")
        }
        if let gpu = hardware.gpuCoreCount { parts.append("\(gpu)-core GPU") }
        return parts.isEmpty ? "Not available" : parts.joined(separator: ", ")
    }

    static func memoryText(_ hardware: HardwareInfo) -> String {
        guard let memory = hardware.memoryBytes else { return "Not available" }
        let gigabytes = Int((Double(memory) / 1_073_741_824).rounded())
        return ["\(gigabytes) GB", hardware.memoryType].compactMap { $0 }.joined(separator: " ")
    }

    static func storageText(_ storage: StorageInfo) -> String {
        let device = storage.devices.first(where: { $0.isInternal == true }) ?? storage.devices.first
        guard let device else { return "Not available" }
        let capacity = device.capacityBytes.map(bytes) ?? "Unknown capacity"
        return "\(capacity) (\(device.model ?? device.name))"
    }

    static func osText(_ hardware: HardwareInfo) -> String {
        guard let version = hardware.osVersion else { return "Not available" }
        return hardware.osBuild.map { "macOS \(version) (\($0))" } ?? "macOS \(version)"
    }

    static func displayText(_ display: DisplayInfo) -> String {
        var parts: [String] = [display.displayType ?? display.name]
        if let width = display.pixelWidth, let height = display.pixelHeight { parts.append("\(width) x \(height)") }
        if let refresh = display.refreshRateHz, let hertz = ProfilerValue.clampedInt(refresh, to: 0...1_000) { parts.append("\(hertz) Hz") }
        if display.supportsEDR == true { parts.append("EDR") }
        return parts.joined(separator: ", ")
    }

    static func adapterText(_ battery: BatteryInfo) -> String {
        guard battery.externalPowerConnected == true else {
            return battery.externalPowerConnected == false ? "Not connected" : "Not available"
        }
        let watts = battery.adapterWatts.map { "\($0) W" }
        return [battery.adapterName, watts].compactMap { $0 }.joined(separator: ", ").reportNonEmpty ?? "Connected"
    }

    static func ownershipIndicatorText(_ securityVerified: Bool) -> String {
        securityVerified ? "No local red flags — still confirm by erase + online Setup Assistant" : "Not clear — verification required"
    }

    /// Organization names are only printed with full disclosure; otherwise just the count.
    static func profileNamesText(_ names: [String], privacy: SerialPrivacy) -> String {
        guard privacy != .full else { return names.joined(separator: ", ") }
        return names.count == 1 ? "1 profile installed" : "\(names.count) profiles installed"
    }

    static func activationLockText(_ security: SecurityInfo) -> String {
        switch security.activationLockEnabled {
        case .some(true): "Enabled (locked to an Apple Account)"
        case .some(false): "Disabled (local indicator)"
        case .none: security.activationLockRaw.map { "Unknown (\($0))" } ?? "Unknown, verify manually"
        }
    }

    static func text(_ value: String?) -> String { value?.reportNonEmpty ?? "Not available" }
    static func text(_ value: Int?) -> String { value.map { String($0) } ?? "Not available" }
    static func yesNo(_ value: Bool?) -> String { value.map { $0 ? "Yes" : "No" } ?? "Not available" }
    static func onOff(_ value: Bool?) -> String { value.map { $0 ? "On" : "Off" } ?? "Not available" }

    static func bytes(_ value: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: value), countStyle: .file)
    }

    static func number(_ value: Double) -> String {
        value >= 100 ? String(format: "%.0f", value) : String(format: "%.1f", value)
    }

    static func dateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateStyle = .long
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

private extension String {
    var reportNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
