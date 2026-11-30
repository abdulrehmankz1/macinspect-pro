import Foundation

public enum SystemProfilerDetailLevel: String, Sendable, Hashable {
    case mini, basic, full
}

/// smartctl is only run from these Homebrew locations, when the user opted in and `SmartctlProbe.trustProblem` passes.
public enum SmartctlBinary: String, Sendable, CaseIterable, Hashable {
    case homebrewAppleSilicon = "/opt/homebrew/bin/smartctl"
    case homebrewIntel = "/usr/local/bin/smartctl"

    public static var installed: SmartctlBinary? {
        allCases.first { FileManager.default.isExecutableFile(atPath: $0.rawValue) }
    }
}

public enum LaunchdService: String, Sendable, Hashable {
    case openSSH = "com.openssh.sshd"
    case screenSharing = "com.apple.screensharing"
}

public enum MonitoredProcess: String, Sendable, Hashable {
    case ardAgent = "ARDAgent"
}

/// The complete allowlist of read-only commands the app may execute, each with fixed arguments.
public enum AllowedCommand: Sendable, Hashable {
    case systemProfiler([SystemProfilerDataType], detailLevel: SystemProfilerDetailLevel)
    case csrutilStatus
    case fdesetupStatus
    case spctlStatus
    case profilesEnrollmentStatus
    case pmsetThermal
    case launchctlPrintDisabledSystem
    case launchctlPrintService(LaunchdService)
    case processRunning(MonitoredProcess)
    case smartctlHealth(SmartctlBinary, bsdDevice: String)

    public struct Invocation: Sendable, Hashable {
        public let executable: String
        public let arguments: [String]
    }

    /// nil when arguments fail validation; such commands are never launched.
    public var invocation: Invocation? {
        switch self {
        case let .systemProfiler(types, detailLevel):
            guard !types.isEmpty else { return nil }
            return Invocation(
                executable: "/usr/sbin/system_profiler",
                arguments: ["-json", "-detailLevel", detailLevel.rawValue] + types.map(\.rawValue)
            )
        case .csrutilStatus:
            return Invocation(executable: "/usr/bin/csrutil", arguments: ["status"])
        case .fdesetupStatus:
            return Invocation(executable: "/usr/bin/fdesetup", arguments: ["status"])
        case .spctlStatus:
            return Invocation(executable: "/usr/sbin/spctl", arguments: ["--status"])
        case .profilesEnrollmentStatus:
            return Invocation(executable: "/usr/bin/profiles", arguments: ["status", "-type", "enrollment"])
        case .pmsetThermal:
            return Invocation(executable: "/usr/bin/pmset", arguments: ["-g", "therm"])
        case .launchctlPrintDisabledSystem:
            return Invocation(executable: "/bin/launchctl", arguments: ["print-disabled", "system"])
        case let .launchctlPrintService(service):
            return Invocation(executable: "/bin/launchctl", arguments: ["print", "system/\(service.rawValue)"])
        case let .processRunning(process):
            return Invocation(executable: "/usr/bin/pgrep", arguments: ["-x", process.rawValue])
        case let .smartctlHealth(binary, device):
            guard Self.isValidBSDDisk(device) else { return nil }
            return Invocation(executable: binary.rawValue, arguments: ["-a", "-j", device])
        }
    }

    /// Accepts whole-disk names such as "disk0" only.
    static func isValidBSDDisk(_ name: String) -> Bool {
        guard name.hasPrefix("disk") else { return false }
        let digits = name.dropFirst(4)
        return !digits.isEmpty && digits.count <= 3 && digits.allSatisfy { $0.isASCII && $0.isNumber }
    }
}
