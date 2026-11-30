import Foundation

extension DiagnosticEvaluator {
    static let securityPassLimitation = "This does not prove permanent release: only the seller removing the Mac from their Apple Account (Find My), then erasing it and completing online Setup Assistant (which shows Activation Lock and Remote Management screens), confirms ownership and management status."

    static let protectionsDisabledLimitation = "With system protections disabled, software readings — including ownership checks — could be falsified."

    static let hiddenProfilesLimitation = "Profiles installed at the device level may not be visible without administrator rights; check System Settings › Privacy & Security › Profiles."

    static let eraseVerification = "Before paying: have the seller sign out of Find My / remove the Mac from their Apple Account, erase it (Erase All Content and Settings or Recovery), then complete online Setup Assistant in front of you."

    static func securityChecks(_ security: SecurityInfo, hardware: HardwareInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> [CheckResult] {
        [activationLockCheck(security, hardware: hardware, spec: spec, factory: factory),
         mdmCheck(security, factory: factory), depCheck(security, factory: factory), profilesCheck(security, factory: factory),
         sipCheck(security, factory: factory), gatekeeperCheck(security, factory: factory),
         fileVaultCheck(security, factory: factory), remoteAccessCheck(security, factory: factory),
         secureBootCheck(security, hardware: hardware, spec: spec, factory: factory)]
    }

    /// True on T2 and Apple silicon Macs, false on pre-T2 Intel, nil when that cannot be determined.
    static func hasSecurityChip(_ security: SecurityInfo, hardware: HardwareInfo, spec: MacModelSpec?) -> Bool? {
        let fallback: Bool? = hardware.isAppleSilicon ? true : nil
        return spec?.supportsActivationLock ?? security.hasSecureEnclaveChip ?? fallback
    }

    static func activationLockCheck(_ security: SecurityInfo, hardware: HardwareInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> CheckResult {
        let title = "Activation Lock"
        var evidence = [Evidence("Activation Lock", EvalFormat.onOff(security.activationLockEnabled))]
        if let raw = security.activationLockRaw { evidence.append(Evidence("Reported value", raw)) }
        let applicable = hasSecurityChip(security, hardware: hardware, spec: spec)
        switch security.activationLockEnabled {
        case .some(true):
            return factory.make("security.activationLock", .security, title, .fail,
                                "Activation Lock is ON — the Mac is tied to someone's Apple Account.", evidence: evidence,
                                recommendation: "The seller must sign out of Find My / remove the Mac from their Apple Account, then erase it.",
                                critical: true)
        case .some(false):
            return factory.make("security.activationLock", .security, title, .pass,
                                "Activation Lock is reported off on this Mac.", evidence: evidence,
                                limitations: ["Local indicator only — confirm after erase + online Setup Assistant.", securityPassLimitation],
                                recommendation: eraseVerification, critical: true)
        case .none:
            if applicable == false {
                return factory.make("security.activationLock", .security, title, .notSupported,
                                    "This Intel Mac has no T2 chip, so Activation Lock does not exist on it.", evidence: evidence,
                                    limitations: ["Find My can still remote-lock pre-T2 Macs with a firmware PIN; the seller must sign out of Find My."],
                                    recommendation: eraseVerification)
            }
            return factory.make("security.activationLock", .security, title, .unknown,
                                "Activation Lock status could not be read.", evidence: evidence,
                                limitations: ["Only an erase followed by online Setup Assistant reveals Activation Lock."],
                                recommendation: eraseVerification, critical: true)
        }
    }

    static func mdmCheck(_ security: SecurityInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "MDM Enrollment"
        let evidence = [Evidence("MDM enrolled", EvalFormat.yesNo(security.mdmEnrolled))]
        switch security.mdmEnrolled {
        case .some(true):
            return factory.make("security.mdm", .security, title, .fail,
                                "The Mac is enrolled in an organization's device management (MDM).", evidence: evidence,
                                recommendation: "Ask the organization to release the Mac from its MDM and Apple Business/School Manager.",
                                critical: true)
        case .some(false):
            return factory.make("security.mdm", .security, title, .pass, "Not enrolled in MDM.", evidence: evidence,
                                limitations: [securityPassLimitation], critical: true)
        case .none:
            return factory.make("security.mdm", .security, title, .unknown, "MDM enrollment could not be read.",
                                evidence: evidence, recommendation: eraseVerification, critical: true)
        }
    }

    static func depCheck(_ security: SecurityInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "Automated Device Enrollment (DEP)"
        let evidence = [Evidence("DEP enrolled", EvalFormat.yesNo(security.depEnrolled)),
                        Evidence("Cloud configuration record", EvalFormat.yesNo(security.cloudConfigRecordPresent))]
        if security.depEnrolled == true {
            return factory.make("security.dep", .security, title, .fail,
                                "Enrolled via Automated Device Enrollment — an organization owns this Mac's management.",
                                evidence: evidence,
                                recommendation: "The organization must release the serial number from Apple Business/School Manager.",
                                critical: true)
        }
        if security.cloudConfigRecordPresent == true {
            return factory.make("security.dep", .security, title, .warning,
                                "A cloud configuration record exists: the Mac may be assigned in Apple Business Manager; Remote Management can appear after erase.",
                                evidence: evidence, limitations: [securityPassLimitation],
                                recommendation: eraseVerification, critical: true)
        }
        guard security.depEnrolled != nil else {
            return factory.make("security.dep", .security, title, .unknown, "DEP enrollment could not be read.",
                                evidence: evidence, recommendation: eraseVerification, critical: true)
        }
        return factory.make("security.dep", .security, title, .pass, "Not enrolled via Automated Device Enrollment.",
                            evidence: evidence,
                            limitations: ["An organization can still assign the serial number in Apple Business Manager later.", securityPassLimitation],
                            critical: true)
    }

    static func profilesCheck(_ security: SecurityInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "Configuration Profiles"
        guard let count = security.configurationProfileCount else {
            return factory.make("security.profiles", .security, title, .unknown, "Installed profiles could not be read.")
        }
        var evidence = [Evidence("Installed profiles", "\(count)")]
        evidence += security.profileNames.map { Evidence(Redaction.profileLabel, $0, isSensitive: true) }
        if count > 0 {
            return factory.make("security.profiles", .security, title, .warning,
                                "\(count) configuration profile(s) installed — they can restrict or monitor the Mac.",
                                evidence: evidence, recommendation: "Ask the seller to remove them; an erase removes them too.")
        }
        return factory.make("security.profiles", .security, title, .pass, "No configuration profiles installed.",
                            evidence: evidence, limitations: [hiddenProfilesLimitation, securityPassLimitation],
                            recommendation: "Confirm in System Settings › Privacy & Security › Profiles that no profiles are listed.")
    }

    private static func toggleCheck(
        id: String, title: String, value: Bool?, factory: EvalResultFactory, onSummary: String, offSummary: String,
        offRecommendation: String, offCritical: Bool = false, offLimitations: [String] = []
    ) -> CheckResult {
        let evidence = [Evidence(title, EvalFormat.onOff(value))]
        switch value {
        case .some(true):
            return factory.make(id, .security, title, .pass, onSummary, evidence: evidence, limitations: [securityPassLimitation])
        case .some(false):
            return factory.make(id, .security, title, .warning, offSummary, evidence: evidence, limitations: offLimitations,
                                recommendation: offRecommendation, critical: offCritical)
        case .none:
            return factory.make(id, .security, title, .unknown, "\(title) status could not be read.", evidence: evidence)
        }
    }

    static func sipCheck(_ security: SecurityInfo, factory: EvalResultFactory) -> CheckResult {
        toggleCheck(id: "security.sip", title: "System Integrity Protection", value: security.sipEnabled, factory: factory,
                    onSummary: "System Integrity Protection is enabled.",
                    offSummary: "System Integrity Protection is disabled — the system was deliberately modified.",
                    offRecommendation: "Re-enable SIP from Recovery (csrutil enable) or erase and reinstall macOS.",
                    offCritical: true, offLimitations: [protectionsDisabledLimitation])
    }

    static func gatekeeperCheck(_ security: SecurityInfo, factory: EvalResultFactory) -> CheckResult {
        toggleCheck(id: "security.gatekeeper", title: "Gatekeeper", value: security.gatekeeperEnabled, factory: factory,
                    onSummary: "Gatekeeper is enabled.",
                    offSummary: "Gatekeeper is disabled — unsigned software can run freely.",
                    offRecommendation: "An erase and clean macOS install restores the default.")
    }

    static func fileVaultCheck(_ security: SecurityInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "FileVault"
        let evidence = [Evidence("FileVault", EvalFormat.onOff(security.fileVaultEnabled))]
        guard let enabled = security.fileVaultEnabled else {
            return factory.make("security.fileVault", .security, title, .unknown, "FileVault status could not be read.",
                                evidence: evidence)
        }
        let summary = enabled
            ? "FileVault is on — not a defect; the seller's data is encrypted and must be erased before handover."
            : "FileVault is off — not a defect; the seller should still erase the Mac before handover."
        return factory.make("security.fileVault", .security, title, .pass, summary, evidence: evidence,
                            limitations: [securityPassLimitation], recommendation: eraseVerification)
    }

    static func remoteAccessCheck(_ security: SecurityInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "Remote Access"
        let flags: [(name: String, value: Bool?)] = [
            ("Remote Management", security.remoteManagementEnabled),
            ("Remote Login (SSH)", security.remoteLoginEnabled),
            ("Screen Sharing", security.screenSharingEnabled)
        ]
        let evidence = flags.map { Evidence($0.name, EvalFormat.onOff($0.value)) }
        let enabled = flags.filter { $0.value == true }.map { $0.name }
        if !enabled.isEmpty {
            return factory.make("security.remoteManagement", .security, title, .warning,
                                "Remote access is enabled: " + enabled.joined(separator: ", ") + ".", evidence: evidence,
                                recommendation: "Someone else may be able to control this Mac; erase it before use.")
        }
        let unread = flags.filter { $0.value == nil }.map { $0.name }
        if unread.count == flags.count {
            return factory.make("security.remoteManagement", .security, title, .unknown,
                                "Remote access settings could not be read.", evidence: evidence,
                                recommendation: "Check System Settings › General › Sharing for Remote Management, Remote Login and Screen Sharing.")
        }
        if !unread.isEmpty {
            return factory.make("security.remoteManagement", .security, title, .unknown,
                                "Remote access could not be fully confirmed: " + unread.joined(separator: ", ") + " could not be read.",
                                evidence: evidence, limitations: ["An unreadable setting is not proof that it is off."],
                                recommendation: "Check System Settings › General › Sharing for Remote Management, Remote Login and Screen Sharing.")
        }
        return factory.make("security.remoteManagement", .security, title, .pass, "No remote access services are enabled.",
                            evidence: evidence, limitations: [securityPassLimitation])
    }

    static func secureBootCheck(_ security: SecurityInfo, hardware: HardwareInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> CheckResult {
        let title = "Secure Boot"
        guard let policy = security.secureBootPolicy?.trimmingCharacters(in: .whitespacesAndNewlines), !policy.isEmpty else {
            if hasSecurityChip(security, hardware: hardware, spec: spec) == false {
                return factory.make("security.secureBoot", .security, title, .notSupported,
                                    "This Intel Mac has no T2 chip, so Secure Boot does not exist on it.")
            }
            return factory.make("security.secureBoot", .security, title, .unknown,
                                "Secure Boot policy could not be read without Recovery or administrator access.",
                                limitations: ["Startup Security Utility in Recovery shows the policy."])
        }
        let evidence = [Evidence("Policy", policy)]
        let lower = policy.lowercased()
        if lower.contains("full") {
            return factory.make("security.secureBoot", .security, title, .pass, "Secure Boot: \(policy).", evidence: evidence,
                                limitations: [securityPassLimitation])
        }
        if ["reduced", "permissive", "medium", "no security"].contains(where: { lower.contains($0) }) {
            return factory.make("security.secureBoot", .security, title, .warning,
                                "Secure Boot lowered to \(policy) — the boot chain was deliberately relaxed.", evidence: evidence,
                                limitations: [protectionsDisabledLimitation],
                                recommendation: "Restore Full Security in Startup Security Utility (Recovery).", critical: true)
        }
        return factory.make("security.secureBoot", .security, title, .unknown,
                            "Unrecognised Secure Boot policy \"\(policy)\".", evidence: evidence)
    }
}
