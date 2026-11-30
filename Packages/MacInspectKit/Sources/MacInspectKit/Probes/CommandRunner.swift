import Foundation

public struct CommandResult: Sendable, Hashable {
    public var stdoutData: Data
    public var stderr: String
    /// nil when the process did not exit normally (launch failure, timeout, signal).
    public var exitCode: Int32?
    public var timedOut: Bool
    public var launchError: String?
    /// True when output hit the capture cap and the process was stopped.
    public var truncated: Bool

    public init(
        stdoutData: Data = Data(), stderr: String = "", exitCode: Int32? = nil, timedOut: Bool = false,
        launchError: String? = nil, truncated: Bool = false
    ) {
        self.stdoutData = stdoutData; self.stderr = stderr; self.exitCode = exitCode
        self.timedOut = timedOut; self.launchError = launchError; self.truncated = truncated
    }

    public var stdout: String { String(decoding: stdoutData, as: UTF8.self) }
    public var combinedOutput: String { stdout + "\n" + stderr }
    public var didComplete: Bool { launchError == nil && !timedOut && exitCode != nil }
    public var succeeded: Bool { didComplete && exitCode == 0 }

    /// One-line diagnostic for `collectionErrors`.
    public func failureDescription(_ label: String) -> String {
        if let launchError { return "\(label): could not run (\(launchError))." }
        if timedOut { return "\(label): timed out." }
        if truncated && exitCode == nil { return "\(label): output exceeded the size limit and was stopped." }
        guard let exitCode else { return "\(label): terminated abnormally." }
        let detail = stderr.split(whereSeparator: \.isNewline).first.map { " — \($0)" } ?? ""
        return "\(label): exited with code \(exitCode)\(detail)."
    }
}

/// Runs allowlisted commands off the cooperative pool with a timeout. Never throws; non-zero exits are reported.
public enum CommandRunner {
    /// Per-stream capture cap.
    static let outputLimitBytes = 16 * 1_048_576
    /// Fixed, minimal environment so inherited variables (DYLD_*, PATH) cannot influence system tools.
    static let environment = ["LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]

    public static func run(_ command: AllowedCommand, timeout: TimeInterval = 20) async -> CommandResult {
        guard let invocation = command.invocation else {
            return CommandResult(launchError: "arguments rejected by allowlist")
        }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: CommandRunner.execute(invocation, timeout: timeout))
            }
        }
    }

    private static func execute(_ invocation: AllowedCommand.Invocation, timeout: TimeInterval) -> CommandResult {
        guard FileManager.default.isExecutableFile(atPath: invocation.executable) else {
            return CommandResult(launchError: "\(invocation.executable) not found")
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: invocation.executable)
        process.arguments = invocation.arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        let stdoutReader = PipeReader(handle: stdoutPipe.fileHandleForReading, limit: outputLimitBytes)
        let stderrReader = PipeReader(handle: stderrPipe.fileHandleForReading, limit: outputLimitBytes)

        do {
            try process.run()
        } catch {
            return CommandResult(launchError: error.localizedDescription)
        }

        // Drain both pipes concurrently so large outputs (system_profiler JSON) never block the child.
        let readers = DispatchGroup()
        for reader in [stdoutReader, stderrReader] {
            DispatchQueue.global(qos: .utility).async(group: readers) {
                reader.drain()
            }
        }

        // Monotonic clock: wall-clock changes cannot shorten or extend the timeout.
        let seconds = timeout.isFinite ? min(max(timeout, 1), 3_600) : 20
        let timeoutNanos = UInt64(seconds * 1_000_000_000)
        let start = DispatchTime.now().uptimeNanoseconds
        while process.isRunning && DispatchTime.now().uptimeNanoseconds &- start < timeoutNanos
            && !stdoutReader.isTruncated && !stderrReader.isTruncated {
            usleep(20_000)
        }

        let truncated = stdoutReader.isTruncated || stderrReader.isTruncated
        var timedOut = false
        if process.isRunning {
            timedOut = !truncated
            process.terminate()
            let killStart = DispatchTime.now().uptimeNanoseconds
            while process.isRunning && DispatchTime.now().uptimeNanoseconds &- killStart < 1_000_000_000 {
                usleep(20_000)
            }
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
        }
        process.waitUntilExit()
        if readers.wait(timeout: .now() + 2) == .timedOut {
            // A lingering grandchild can hold the pipe open; closing our end lets the reader threads finish.
            stdoutReader.close()
            stderrReader.close()
        }

        let exitedNormally = process.terminationReason == .exit && !timedOut
        return CommandResult(
            stdoutData: stdoutReader.data,
            stderr: String(decoding: stderrReader.data, as: UTF8.self),
            exitCode: exitedNormally ? process.terminationStatus : nil,
            timedOut: timedOut,
            truncated: truncated || stdoutReader.isTruncated || stderrReader.isTruncated
        )
    }
}

/// Collects a pipe's contents incrementally on a background thread, up to a byte limit.
private final class PipeReader: @unchecked Sendable {
    private let handle: FileHandle
    private let limit: Int
    private let lock = NSLock()
    private var buffer = Data()
    private var overflowed = false

    init(handle: FileHandle, limit: Int) {
        self.handle = handle
        self.limit = limit
    }

    func drain() {
        while true {
            let chunk: Data
            do {
                guard let next = try handle.read(upToCount: 65_536), !next.isEmpty else { return }
                chunk = next
            } catch {
                return
            }
            lock.lock()
            let room = limit - buffer.count
            if chunk.count > room {
                buffer.append(chunk.prefix(max(room, 0)))
                overflowed = true
            } else {
                buffer.append(chunk)
            }
            let stop = overflowed
            lock.unlock()
            if stop { return }
        }
    }

    func close() {
        try? handle.close()
    }

    var data: Data {
        lock.lock()
        defer { lock.unlock() }
        return buffer
    }

    var isTruncated: Bool {
        lock.lock()
        defer { lock.unlock() }
        return overflowed
    }
}
