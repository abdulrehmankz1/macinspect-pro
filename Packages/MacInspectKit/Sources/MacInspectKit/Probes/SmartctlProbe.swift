import Foundation

/// Runs `smartctl -a -j` only when the user opted in and the Homebrew binary passes trust checks. Never installs anything.
public enum SmartctlProbe {
    static let trustedCellarPrefixes = ["/opt/homebrew/Cellar/smartmontools/", "/usr/local/Cellar/smartmontools/"]

    public static var isInstalled: Bool { SmartctlBinary.installed != nil }

    public static func read(bsdName: String, errors: inout [String]) async -> SMARTDetails? {
        guard let binary = SmartctlBinary.installed else { return nil }
        if let problem = trustProblem(atPath: binary.rawValue) {
            errors.append("smartctl: not run — \(problem)")
            return nil
        }
        let result = await CommandRunner.run(.smartctlHealth(binary, bsdDevice: bsdName), timeout: 20)
        // smartctl uses a bitmask exit status, so non-zero does not imply missing data.
        if let details = SmartctlParser.parse(result.stdoutData) {
            return details
        }
        errors.append(result.failureDescription("smartctl \(bsdName)"))
        return nil
    }

    /// nil when the binary is safe to run; otherwise why it was rejected.
    static func trustProblem(atPath path: String, cellarPrefixes: [String] = SmartctlProbe.trustedCellarPrefixes) -> String? {
        var link = stat()
        guard lstat(path, &link) == 0 else { return "\(path) could not be inspected." }
        var resolved = path
        if (link.st_mode & S_IFMT) == S_IFLNK {
            resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
            guard cellarPrefixes.contains(where: { resolved.hasPrefix($0) }) else {
                return "\(path) links outside the Homebrew smartmontools Cellar."
            }
        }
        var file = stat()
        guard lstat(resolved, &file) == 0, (file.st_mode & S_IFMT) == S_IFREG else {
            return "\(resolved) is not a regular file."
        }
        guard file.st_uid == getuid() || file.st_uid == 0 else { return "\(resolved) is owned by another user." }
        guard (file.st_mode & 0o022) == 0 else { return "\(resolved) is writable by group or others." }
        let parent = (resolved as NSString).deletingLastPathComponent
        var folder = stat()
        guard stat(parent, &folder) == 0, (folder.st_mode & S_IFMT) == S_IFDIR else {
            return "\(parent) could not be inspected."
        }
        guard (folder.st_mode & 0o022) == 0 else { return "\(parent) is writable by group or others." }
        return nil
    }
}
