import Foundation

extension DiagnosticEvaluator {
    /// Apple's service threshold for every 2017+ MacBook battery.
    static let batteryCycleLimit = 1000
    static let batteryCycleWarning = 800
    static let batteryHealthPass = 85.0
    static let batteryHealthFail = 80.0
    static let batteryTemperatureWarning = 45.0

    // MARK: Battery

    static func batteryHealthPercent(_ battery: BatteryInfo) -> Double? {
        if let reported = battery.reportedMaxCapacityPercent { return Double(reported) }
        guard let max = battery.maxCapacitymAh, let design = battery.designCapacitymAh, design > 0 else { return nil }
        return Double(max) / Double(design) * 100
    }

    static func batteryChecks(_ snapshot: SystemSnapshot, spec: MacModelSpec?, factory: EvalResultFactory) -> [CheckResult] {
        let battery = snapshot.battery
        guard battery.isPresent else {
            let macBook = isMacBook(snapshot.hardware, spec: spec)
            let health = macBook
                ? factory.make("battery.health", .battery, "Battery Health", .fail,
                               "No battery detected on a MacBook — the battery is missing, disconnected or failed.",
                               recommendation: "Have the battery inspected before buying.")
                : factory.make("battery.health", .battery, "Battery Health", .notSupported, "No battery reported on this Mac.")
            let reason = macBook ? "Could not be read because no battery was detected on this MacBook." : "No battery reported on this Mac."
            let status: TestStatus = macBook ? .unknown : .notSupported
            let others: [(id: String, title: String)] = [
                ("battery.cycles", "Cycle Count"), ("battery.condition", "Battery Condition"),
                ("battery.charging", "Charging"), ("battery.temperature", "Battery Temperature"),
                ("battery.designCapacityMatch", designMatchTitle), ("battery.age", batteryAgeTitle),
                ("battery.cycleConsistency", cycleConsistencyTitle)
            ]
            let unavailable: [CheckResult] = others.map { factory.make($0.id, .battery, $0.title, status, reason) }
            return [health] + unavailable
        }
        let isAppleSilicon = spec?.isAppleSilicon ?? snapshot.hardware.isAppleSilicon
        return [batteryHealthCheck(battery, factory: factory), batteryCycleCheck(battery, factory: factory),
                batteryConditionCheck(battery, factory: factory), batteryChargingCheck(battery, factory: factory),
                batteryTemperatureCheck(battery, factory: factory),
                batteryDesignMatchCheck(battery, spec: spec, factory: factory),
                batteryAgeCheck(battery, isAppleSilicon: isAppleSilicon, spec: spec, collectedAt: snapshot.collectedAt, factory: factory),
                batteryCycleConsistencyCheck(battery, spec: spec, collectedAt: snapshot.collectedAt, factory: factory)]
    }

    // MARK: Battery originality

    static let designMatchTitle = "Battery Matches Original Spec"
    static let batteryAgeTitle = "Battery Age vs Mac"
    static let cycleConsistencyTitle = "Cycle Count Plausibility"
    /// Allowed difference, in percent, between reported and catalog design capacity.
    static let batteryDesignTolerancePercent = 8
    static let lowCycleThreshold = 50
    static let lowCycleMinimumModelAgeYears = 3

    enum BatteryDateFinding: Equatable {
        case consistent, replaced, implausible
    }

    /// Made in the release year + 2 or later suggests a replacement; far-past or future dates are treated as misreads.
    static func batteryDateFinding(_ date: Date, modelYear: Int, collectedAt: Date) -> BatteryDateFinding {
        let year = BatteryRegistryParser.utcCalendar.component(.year, from: date)
        if date > collectedAt.addingTimeInterval(31 * 86_400) || year < modelYear - 2 { return .implausible }
        return year >= modelYear + 2 ? .replaced : .consistent
    }

    static func batteryDesignMatchCheck(_ battery: BatteryInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> CheckResult {
        let id = "battery.designCapacityMatch"
        let limitations = ["Software can't prove a battery is genuine; a matching value is consistent with, not proof of, an original part."]
        guard let reference = spec?.batteryDesignCapacitymAh, reference > 0 else {
            return factory.make(id, .battery, designMatchTitle, .notSupported, "No reference capacity for this model.",
                                limitations: limitations)
        }
        var evidence = [Evidence("Original design capacity (approx.)", "\(reference) mAh")]
        guard let design = battery.designCapacitymAh, design > 0 else {
            return factory.make(id, .battery, designMatchTitle, .unknown, "The battery's design capacity could not be read.",
                                evidence: evidence, limitations: limitations)
        }
        let difference = abs(design - reference)
        let deviation = Double(difference) / Double(reference) * 100
        evidence.insert(Evidence("Reported design capacity", "\(design) mAh"), at: 0)
        evidence.append(Evidence("Difference", EvalFormat.percent(deviation)))
        // Compared in exact arithmetic so the ±8% boundary is not subject to rounding.
        if Double(difference) * 100 <= Double(batteryDesignTolerancePercent) * Double(reference) {
            return factory.make(id, .battery, designMatchTitle, .pass, "Design capacity matches this model's original battery.",
                                evidence: evidence, limitations: limitations)
        }
        return factory.make(id, .battery, designMatchTitle, .warning,
                            "Design capacity differs from this model's original battery by \(EvalFormat.percent(deviation)) — the battery may have been replaced with a non-Apple part. Ask for a repair receipt.",
                            evidence: evidence, limitations: limitations,
                            recommendation: "Ask the seller who replaced the battery and for the repair receipt.")
    }

    static func batteryAgeCheck(
        _ battery: BatteryInfo, isAppleSilicon: Bool, spec: MacModelSpec?, collectedAt: Date, factory: EvalResultFactory
    ) -> CheckResult {
        let id = "battery.age"
        let limitations = ["The date comes from the battery's own gauge; models sold for several years can ship with batteries made after the release year."]
        guard let date = battery.manufactureDate else {
            if isAppleSilicon {
                return factory.make(id, .battery, batteryAgeTitle, .notSupported,
                                    "Apple silicon Macs don't expose the battery manufacture date in a documented format, so it isn't read.")
            }
            return factory.make(id, .battery, batteryAgeTitle, .unknown, "The battery manufacture date could not be read.",
                                limitations: limitations)
        }
        let made = EvalFormat.monthYear(date)
        var evidence = [Evidence("Battery manufactured", made)]
        guard let spec else {
            return factory.make(id, .battery, batteryAgeTitle, .notSupported,
                                "No release year for this model to compare the battery date with.", evidence: evidence,
                                limitations: [noCatalogLimitation])
        }
        evidence.append(Evidence("Model released", "\(spec.year)"))
        switch batteryDateFinding(date, modelYear: spec.year, collectedAt: collectedAt) {
        case .implausible:
            return factory.make(id, .battery, batteryAgeTitle, .unknown,
                                "The reported battery date (\(made)) is not plausible for this Mac, so it can't be interpreted.",
                                evidence: evidence, limitations: limitations)
        case .replaced:
            return factory.make(id, .battery, batteryAgeTitle, .warning,
                                "Battery was made in \(made), after this model was released — it was likely replaced. Replacement isn't a defect; ask whether it was done by Apple or an authorised provider.",
                                evidence: evidence, limitations: limitations,
                                recommendation: "Ask for the repair receipt or Apple service record.")
        case .consistent:
            return factory.make(id, .battery, batteryAgeTitle, .pass,
                                "Battery was made in \(made), consistent with this model's \(spec.year) release.",
                                evidence: evidence, limitations: limitations)
        }
    }

    static func batteryCycleConsistencyCheck(
        _ battery: BatteryInfo, spec: MacModelSpec?, collectedAt: Date, factory: EvalResultFactory
    ) -> CheckResult {
        let id = "battery.cycleConsistency"
        guard let cycles = battery.cycleCount else {
            return factory.make(id, .battery, cycleConsistencyTitle, .unknown, "Cycle count could not be read.")
        }
        var evidence = [Evidence("Cycle count", "\(cycles)")]
        guard let spec else {
            return factory.make(id, .battery, cycleConsistencyTitle, .notSupported,
                                "No release year for this model to judge the cycle count against.", evidence: evidence,
                                limitations: [noCatalogLimitation])
        }
        let modelAge = BatteryRegistryParser.utcCalendar.component(.year, from: collectedAt) - spec.year
        evidence.append(Evidence("Model age", "About \(max(modelAge, 0)) years (released \(spec.year))"))
        let replacedOn = battery.manufactureDate.flatMap { (date: Date) -> Date? in
            batteryDateFinding(date, modelYear: spec.year, collectedAt: collectedAt) == .replaced ? date : nil
        }
        if let replacedOn { evidence.append(Evidence("Battery manufactured", EvalFormat.monthYear(replacedOn))) }
        guard modelAge >= lowCycleMinimumModelAgeYears, cycles < lowCycleThreshold else {
            return factory.make(id, .battery, cycleConsistencyTitle, .pass,
                                "\(cycles) cycles is plausible for a Mac released in \(spec.year).", evidence: evidence)
        }
        if let replacedOn {
            return factory.make(id, .battery, cycleConsistencyTitle, .pass,
                                "Low cycle count is expected: the battery appears to have been replaced (made \(EvalFormat.monthYear(replacedOn))).",
                                evidence: evidence)
        }
        return factory.make(id, .battery, cycleConsistencyTitle, .warning,
                            "Very low cycle count for a Mac of this age: the battery may have been replaced or the Mac barely used. Ask the seller.",
                            evidence: evidence,
                            limitations: ["A low count is not a defect; it only means the history should be confirmed."],
                            recommendation: "Ask whether the battery was replaced and by whom.")
    }

    static func batteryHealthCheck(_ battery: BatteryInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "Battery Health"
        var evidence: [Evidence] = []
        if let reported = battery.reportedMaxCapacityPercent { evidence.append(Evidence("macOS Maximum Capacity", "\(reported)%")) }
        if let max = battery.maxCapacitymAh { evidence.append(Evidence("Full charge capacity", "\(max) mAh")) }
        if let design = battery.designCapacitymAh { evidence.append(Evidence("Design capacity", "\(design) mAh")) }
        guard let health = batteryHealthPercent(battery) else {
            return factory.make("battery.health", .battery, title, .unknown, "Battery capacity could not be read.",
                                evidence: evidence)
        }
        evidence.append(Evidence("Health", EvalFormat.percent(health)))
        let limitations = ["Capacity is the battery's own estimate and can shift a few percent after calibration cycles."]
        if health >= batteryHealthPass {
            return factory.make("battery.health", .battery, title, .pass,
                                "\(EvalFormat.percent(health)) of original capacity.", evidence: evidence, limitations: limitations)
        }
        if health >= batteryHealthFail {
            return factory.make("battery.health", .battery, title, .warning,
                                "\(EvalFormat.percent(health)) of original capacity — noticeably worn.", evidence: evidence,
                                limitations: limitations, recommendation: "Factor a battery replacement into the price.")
        }
        return factory.make("battery.health", .battery, title, .fail,
                            "\(EvalFormat.percent(health)) of original capacity — below Apple's 80% service level.",
                            evidence: evidence, limitations: limitations,
                            recommendation: "Negotiate for the cost of a battery replacement.")
    }

    static func batteryCycleCheck(_ battery: BatteryInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "Cycle Count"
        guard let cycles = battery.cycleCount else {
            return factory.make("battery.cycles", .battery, title, .unknown, "Cycle count could not be read.")
        }
        let evidence = [Evidence("Cycle count", "\(cycles)"), Evidence("Apple service threshold", "\(batteryCycleLimit) cycles")]
        if cycles >= batteryCycleLimit {
            return factory.make("battery.cycles", .battery, title, .fail,
                                "\(cycles) cycles — at or beyond Apple's \(batteryCycleLimit)-cycle service threshold.",
                                evidence: evidence, recommendation: "Negotiate for the cost of a battery replacement.")
        }
        if cycles >= batteryCycleWarning {
            return factory.make("battery.cycles", .battery, title, .warning,
                                "\(cycles) cycles — approaching the \(batteryCycleLimit)-cycle service threshold.",
                                evidence: evidence)
        }
        return factory.make("battery.cycles", .battery, title, .pass, "\(cycles) cycles.", evidence: evidence)
    }

    static func batteryConditionCheck(_ battery: BatteryInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "Battery Condition"
        guard let condition = battery.condition?.trimmingCharacters(in: .whitespacesAndNewlines), !condition.isEmpty else {
            return factory.make("battery.condition", .battery, title, .unknown, "Battery condition could not be read.")
        }
        let evidence = [Evidence("macOS condition", condition)]
        let lower = condition.lowercased()
        if ["service", "replace", "check"].contains(where: { lower.contains($0) }) {
            return factory.make("battery.condition", .battery, title, .fail,
                                "macOS reports \"\(condition)\".", evidence: evidence,
                                recommendation: "The battery needs service; negotiate or have it replaced first.")
        }
        if lower == "normal" || lower == "good" {
            return factory.make("battery.condition", .battery, title, .pass, "macOS reports \"\(condition)\".", evidence: evidence)
        }
        return factory.make("battery.condition", .battery, title, .warning,
                            "Unrecognised condition \"\(condition)\".", evidence: evidence,
                            limitations: ["Only \"Normal\" is treated as healthy."])
    }

    static func batteryChargingCheck(_ battery: BatteryInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "Charging"
        var evidence = [Evidence("Power adapter connected", EvalFormat.yesNo(battery.externalPowerConnected)),
                        Evidence("Charging", EvalFormat.yesNo(battery.isCharging)),
                        Evidence("Fully charged", EvalFormat.yesNo(battery.fullyCharged))]
        if let charge = battery.currentChargePercent { evidence.append(Evidence("Current charge", "\(charge)%")) }
        if let watts = battery.adapterWatts { evidence.append(Evidence("Adapter", "\(watts) W" + (battery.adapterName.map { " (\($0))" } ?? ""))) }
        guard let connected = battery.externalPowerConnected else {
            return factory.make("battery.charging", .battery, title, .unknown, "Power source state could not be read.",
                                evidence: evidence)
        }
        guard connected else {
            return factory.make("battery.charging", .battery, title, .notTested,
                                "Running on battery; connect the power adapter to test charging.", evidence: evidence)
        }
        if battery.isCharging == true {
            return factory.make("battery.charging", .battery, title, .pass, "Charging from the connected adapter.", evidence: evidence)
        }
        if battery.fullyCharged == true {
            return factory.make("battery.charging", .battery, title, .pass, "Adapter connected; battery fully charged.",
                                evidence: evidence)
        }
        if battery.isCharging == nil {
            return factory.make("battery.charging", .battery, title, .unknown, "Charging state could not be read.",
                                evidence: evidence)
        }
        return factory.make("battery.charging", .battery, title, .warning,
                            "Adapter connected but the battery is not charging.", evidence: evidence,
                            limitations: ["Optimized Battery Charging or a charge limit can pause charging intentionally (often at 80%)."],
                            recommendation: "Disable Optimized Battery Charging temporarily or try another adapter, then re-check.")
    }

    static func batteryTemperatureCheck(_ battery: BatteryInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "Battery Temperature"
        guard let temperature = battery.temperatureCelsius else {
            return factory.make("battery.temperature", .battery, title, .unknown, "Battery temperature could not be read.")
        }
        let evidence = [Evidence("Temperature", "\(EvalFormat.number(temperature)) °C")]
        if temperature > batteryTemperatureWarning {
            return factory.make("battery.temperature", .battery, title, .warning,
                                "Battery is hot (\(EvalFormat.number(temperature)) °C).", evidence: evidence,
                                limitations: ["Heavy load or charging right before the reading can raise temperature temporarily."],
                                recommendation: "Let the Mac cool and re-check; persistent heat can indicate a swelling battery.")
        }
        return factory.make("battery.temperature", .battery, title, .pass,
                            "\(EvalFormat.number(temperature)) °C is within the normal range.", evidence: evidence)
    }

    // MARK: Storage

    static func primaryInternalDrive(_ storage: StorageInfo) -> StorageDevice? {
        storage.devices.first { $0.isInternal == true } ?? storage.devices.first { $0.isInternal == nil }
    }

    static func storageChecks(_ storage: StorageInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> [CheckResult] {
        let drive = primaryInternalDrive(storage)
        return [smartStatusCheck(drive, factory: factory), nvmeHealthCheck(drive, smartctlAvailable: storage.smartctlAvailable, factory: factory),
                capacityCheck(drive, spec: spec, factory: factory), freeSpaceCheck(storage.bootVolume, factory: factory)]
    }

    static func driveEvidence(_ drive: StorageDevice) -> [Evidence] {
        var evidence = [Evidence("Drive", drive.model ?? drive.name)]
        if let capacity = drive.capacityBytes { evidence.append(Evidence("Capacity", EvalFormat.bytes(capacity))) }
        if let proto = drive.protocolName { evidence.append(Evidence("Protocol", proto)) }
        if let trim = drive.trimSupported { evidence.append(Evidence("TRIM", trim ? "Supported" : "Not supported")) }
        return evidence
    }

    static func smartStatusCheck(_ drive: StorageDevice?, factory: EvalResultFactory) -> CheckResult {
        let title = "SMART Status"
        guard let drive else {
            return factory.make("storage.smart", .storage, title, .unknown, "The internal drive could not be read.")
        }
        var evidence = driveEvidence(drive)
        guard let status = drive.smartStatus?.trimmingCharacters(in: .whitespacesAndNewlines), !status.isEmpty else {
            return factory.make("storage.smart", .storage, title, .unknown, "SMART status could not be read for the internal drive.",
                                evidence: evidence)
        }
        evidence.append(Evidence("SMART status", status))
        let limitations = ["macOS only exposes a pass/fail SMART flag; wear and error counters need smartctl."]
        switch status.lowercased() {
        case "verified":
            return factory.make("storage.smart", .storage, title, .pass, "SMART status: Verified.", evidence: evidence,
                                limitations: limitations)
        case let value where value.contains("fail"):
            return factory.make("storage.smart", .storage, title, .fail,
                                "SMART reports the SSD is failing — high risk of data loss.", evidence: evidence,
                                limitations: limitations,
                                recommendation: "Do not buy: the SSD is soldered and requires a logic board repair.", critical: true)
        default:
            return factory.make("storage.smart", .storage, title, .unknown, "SMART status \"\(status)\" could not be interpreted as a health verdict.",
                                evidence: evidence, limitations: limitations)
        }
    }

    static let smartctlTrustLimitation = "Read from smartctl, a third-party tool installed in a user-writable location; a modified copy could report false values."

    static func nvmeHealthCheck(_ drive: StorageDevice?, smartctlAvailable: Bool, factory: EvalResultFactory) -> CheckResult {
        let title = "NVMe Health Log"
        let missingSummary = smartctlAvailable
            ? "smartctl is installed but no health log was read (third-party smartctl reading may be turned off)."
            : "Detailed NVMe health needs smartctl (smartmontools), which is not installed."
        guard let smart = drive?.smart else {
            return factory.make("storage.nvmeHealth", .storage, title, .notSupported, missingSummary,
                                limitations: ["macOS does not expose NVMe wear or error counters without smartctl."])
        }
        // The system_profiler verdict is already judged by storage.smart; never count it twice.
        guard !smart.source.lowercased().hasPrefix("system_profiler") else {
            return factory.make("storage.nvmeHealth", .storage, title, .notSupported,
                                "Detailed NVMe wear counters aren't exposed by macOS. " + missingSummary,
                                evidence: [Evidence("Source", smart.source)],
                                limitations: ["Only the overall SMART status is available; it is reported under SMART Status."])
        }
        var evidence = [Evidence("Source", "smartctl (third-party, user-installed)"), Evidence("Reported by", smart.source)]
        var failures: [String] = []
        var warnings: [String] = []
        var critical = false
        if let passed = smart.overallPassed {
            evidence.append(Evidence("Overall self-assessment", passed ? "Passed" : "Failed"))
            if !passed { failures.append("drive self-assessment failed"); critical = true }
        }
        if let used = smart.percentageUsed {
            evidence.append(Evidence("Percentage used (wear)", "\(used)%"))
            if used >= 90 { failures.append("\(used)% of rated endurance used") } else if used >= 70 { warnings.append("\(used)% of rated endurance used") }
        }
        if let spare = smart.availableSparePercent {
            evidence.append(Evidence("Available spare", "\(spare)%"))
            if let threshold = smart.availableSpareThresholdPercent {
                evidence.append(Evidence("Spare threshold", "\(threshold)%"))
                if spare < threshold { failures.append("available spare below threshold"); critical = true }
            }
        }
        if let errors = smart.mediaErrors {
            evidence.append(Evidence("Media errors", "\(errors)"))
            if errors > 0 { failures.append("\(errors) media/data-integrity errors") }
        }
        if let warning = smart.criticalWarning {
            evidence.append(Evidence("Critical warning", "\(warning)"))
            if warning != 0 { failures.append("controller critical warning flag set"); critical = true }
        }
        if let written = smart.dataWrittenBytes { evidence.append(Evidence("Data written", EvalFormat.bytes(written))) }
        if let hours = smart.powerOnHours { evidence.append(Evidence("Power-on hours", "\(hours)")) }
        if let unsafe = smart.unsafeShutdowns { evidence.append(Evidence("Unsafe shutdowns", "\(unsafe)")) }
        if let temperature = smart.temperatureCelsius { evidence.append(Evidence("Temperature", "\(temperature) °C")) }
        let spareAssessed = smart.availableSparePercent != nil && smart.availableSpareThresholdPercent != nil
        let countersAssessed = smart.percentageUsed != nil || smart.mediaErrors != nil || smart.criticalWarning != nil
        let assessed = smart.overallPassed != nil || countersAssessed || spareAssessed
        let limitations = ["Counters come from the drive controller via smartctl and cannot reveal past repairs.", smartctlTrustLimitation]
        if !failures.isEmpty {
            return factory.make("storage.nvmeHealth", .storage, title, .fail,
                                "SSD health problem: " + failures.joined(separator: "; ") + ".", evidence: evidence,
                                limitations: limitations,
                                recommendation: "The SSD is soldered; a failing drive means a logic board repair.", critical: critical)
        }
        if !warnings.isEmpty {
            return factory.make("storage.nvmeHealth", .storage, title, .warning,
                                "SSD wear is high: " + warnings.joined(separator: "; ") + ".", evidence: evidence,
                                limitations: limitations, recommendation: "Factor heavy SSD wear into the price.")
        }
        guard assessed else {
            return factory.make("storage.nvmeHealth", .storage, title, .unknown,
                                "smartctl ran but returned no readable health counters.", evidence: evidence, limitations: limitations)
        }
        // Third-party readings alone never establish a healthy SSD; macOS must independently report "Verified".
        let macOSVerified = drive?.smartStatus?.lowercased().contains("verified") == true
        guard macOSVerified else {
            return factory.make("storage.nvmeHealth", .storage, title, .warning,
                                "smartctl reports normal counters, but macOS did not independently verify the drive.",
                                evidence: evidence, limitations: limitations,
                                recommendation: "Treat SSD health as unconfirmed; a third-party reading alone is not sufficient.")
        }
        return factory.make("storage.nvmeHealth", .storage, title, .pass, "NVMe health counters are within normal limits.",
                            evidence: evidence, limitations: limitations)
    }

    /// True when a decimal drive capacity is plausibly the given marketing size (formatted capacity is a little lower).
    static func capacity(_ bytes: UInt64, matchesOptionGB option: Int) -> Bool {
        let marketingBytes = option >= 1024 ? Double(option) / 1024 * 1e12 : Double(option) * 1e9
        let ratio = Double(bytes) / marketingBytes
        return ratio >= 0.90 && ratio <= 1.02
    }

    static func capacityCheck(_ drive: StorageDevice?, spec: MacModelSpec?, factory: EvalResultFactory) -> CheckResult {
        let title = "SSD Capacity"
        guard let drive, let bytes = drive.capacityBytes, bytes > 0 else {
            return factory.make("storage.capacity", .storage, title, .unknown, "Internal drive capacity could not be read.")
        }
        var evidence = driveEvidence(drive)
        guard let spec else {
            return factory.make("storage.capacity", .storage, title, .warning,
                                "\(EvalFormat.bytes(bytes)) drive; cannot verify against catalog.", evidence: evidence,
                                limitations: [noCatalogLimitation])
        }
        evidence.append(Evidence("Factory options", spec.storageOptionsGB.map(MacModelSpec.storageLabel).joined(separator: ", ")))
        if let option = spec.storageOptionsGB.first(where: { capacity(bytes, matchesOptionGB: $0) }) {
            return factory.make("storage.capacity", .storage, title, .pass,
                                "Matches the \(MacModelSpec.storageLabel(option)) factory option.", evidence: evidence)
        }
        return factory.make("storage.capacity", .storage, title, .warning,
                            "\(EvalFormat.bytes(bytes)) is not a factory option for this model.", evidence: evidence,
                            limitations: ["Built-in SSDs are soldered on 2018+ models; a non-factory size suggests a board swap or an aftermarket drive."],
                            recommendation: "Ask the seller about storage upgrades or repairs.")
    }

    static func freeSpaceCheck(_ volume: VolumeInfo?, factory: EvalResultFactory) -> CheckResult {
        let title = "Free Space"
        guard let volume, volume.totalBytes > 0 else {
            return factory.make("storage.freeSpace", .storage, title, .unknown, "Boot volume usage could not be read.")
        }
        let fraction = Double(volume.availableBytes) / Double(volume.totalBytes)
        let evidence = [Evidence("Volume", volume.name), Evidence("Available", EvalFormat.bytes(volume.availableBytes)),
                        Evidence("Total", EvalFormat.bytes(volume.totalBytes)), Evidence("Free", EvalFormat.percent(fraction * 100))]
        if fraction < 0.10 {
            return factory.make("storage.freeSpace", .storage, title, .warning,
                                "Less than 10% free — this slows the Mac and skews the SSD benchmark.", evidence: evidence,
                                recommendation: "Expected to be resolved when the seller erases the Mac.")
        }
        return factory.make("storage.freeSpace", .storage, title, .pass, "\(EvalFormat.percent(fraction * 100)) free.", evidence: evidence)
    }
}
