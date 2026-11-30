import Foundation

public struct SecurityProbeResult: Sendable, Hashable {
    public var info: SecurityInfo
    public var errors: [String]

    public init(info: SecurityInfo = .init(), errors: [String] = []) {
        self.info = info; self.errors = errors
    }
}

/// Root-free security checks. Activation Lock, profiles and Secure Boot come from system_profiler and are merged by the provider.
public enum SecurityProbe {
    static let configurationSettingsDirectory = "/private/var/db/ConfigurationProfiles/Settings"
    static let cloudConfigPresentMarkers = [".cloudConfigHasActivationRecord", ".cloudConfigRecordFound"]
    static let cloudConfigAbsentMarkers = [".cloudConfigRecordNotFound", ".cloudConfigNoActivationRecord"]
    static let remoteManagementStateFile = "/Library/Application Support/Apple/Remote Desktop/RemoteManagement.launchd"

    public static func collect() async -> SecurityProbeResult {
        async let csrutil = CommandRunner.run(.csrutilStatus, timeout: 10)
        async let fdesetup = CommandRunner.run(.fdesetupStatus, timeout: 10)
        async let spctl = CommandRunner.run(.spctlStatus, timeout: 10)
        async let profiles = CommandRunner.run(.profilesEnrollmentStatus, timeout: 15)
        async let disabledServices = CommandRunner.run(.launchctlPrintDisabledSystem, timeout: 10)
        async let sshService = CommandRunner.run(.launchctlPrintService(.openSSH), timeout: 10)
        async let ardAgent = CommandRunner.run(.processRunning(.ardAgent), timeout: 10)

        let csrutilResult = await csrutil
        let fdesetupResult = await fdesetup
        let spctlResult = await spctl
        let profilesResult = await profiles
        let disabledResult = await disabledServices
        let sshResult = await sshService
        let ardResult = await ardAgent

        var errors: [String] = []
        var info = SecurityInfo()
        info.sipEnabled = parse(csrutilResult, label: "csrutil status", errors: &errors) { CsrutilParser.parse($0) }
        info.fileVaultEnabled = parse(fdesetupResult, label: "fdesetup status", errors: &errors) { FdesetupParser.parse($0) }
        info.gatekeeperEnabled = parse(spctlResult, label: "spctl --status", errors: &errors) { SpctlParser.parse($0) }

        let enrollment = parse(profilesResult, label: "profiles status", errors: &errors) { ProfilesStatusParser.parse($0) }
        info.depEnrolled = enrollment?.depEnrolled
        info.mdmEnrolled = enrollment?.mdmEnrolled
        info.cloudConfigRecordPresent = cloudConfigRecordPresent(errors: &errors)

        // An empty parse means unrecognised output, which must stay "unknown" rather than "off".
        let parsed = disabledResult.succeeded ? LaunchctlDisabledParser.parse(disabledResult.stdout) : [:]
        let services: [String: Bool]? = parsed.isEmpty ? nil : parsed
        if services == nil {
            errors.append(disabledResult.succeeded ? "launchctl print-disabled: output not recognised."
                                                   : disabledResult.failureDescription("launchctl print-disabled"))
        }
        info.remoteLoginEnabled = remoteLogin(services: services, serviceResult: sshResult)
        // Absent overrides mean the launchd default, which is disabled for screen sharing.
        info.screenSharingEnabled = services.map { $0[LaunchdService.screenSharing.rawValue] ?? false }
        info.remoteManagementEnabled = remoteManagement(agentResult: ardResult)
        if info.remoteManagementEnabled == nil {
            errors.append("Remote Management: state could not be determined.")
        }
        return SecurityProbeResult(info: info, errors: errors)
    }

    private static func parse<T>(
        _ result: CommandResult, label: String, errors: inout [String], parser: (String) -> T?
    ) -> T? {
        guard result.didComplete else {
            errors.append(result.failureDescription(label))
            return nil
        }
        guard let value = parser(result.combinedOutput) else {
            errors.append("\(label): output not recognised.")
            return nil
        }
        return value
    }

    /// DEP/ADE assignment marker written by Setup Assistant; readable without root.
    private static func cloudConfigRecordPresent(errors: inout [String]) -> Bool? {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: configurationSettingsDirectory) else {
            errors.append("DEP record: configuration profile settings folder is not readable.")
            return nil
        }
        let state = cloudConfigState(entries: entries)
        if state == nil { errors.append("DEP record: no cloud configuration marker found.") }
        return state
    }

    /// true for a present-record marker, false only for an explicit not-found marker, nil otherwise.
    static func cloudConfigState(entries: [String]) -> Bool? {
        let names = Set(entries)
        if cloudConfigPresentMarkers.contains(where: { names.contains($0) }) { return true }
        if cloudConfigAbsentMarkers.contains(where: { names.contains($0) }) { return false }
        return nil
    }

    /// sshd is only loaded in the system domain when Remote Login is on: exit 0 = loaded, 113 = not found.
    static func remoteLogin(services: [String: Bool]?, serviceResult: CommandResult) -> Bool? {
        let explicit = services?[LaunchdService.openSSH.rawValue]
        if explicit == false { return false }
        guard serviceResult.didComplete else { return explicit }
        switch serviceResult.exitCode {
        case 0: return true
        case 113: return false
        default: return explicit
        }
    }

    private static func remoteManagement(agentResult: CommandResult) -> Bool? {
        if let state = try? String(contentsOfFile: remoteManagementStateFile, encoding: .utf8),
           state.lowercased().contains("enabled") {
            return true
        }
        guard agentResult.didComplete else { return nil }
        // pgrep: 0 = found, 1 = no match.
        switch agentResult.exitCode {
        case 0: return true
        case 1: return false
        default: return nil
        }
    }
}
