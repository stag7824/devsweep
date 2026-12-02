import Foundation

public struct ShellResult: Sendable {
    public var status: Int32
    public var stdout: String
    public var stderr: String
    public var timedOut: Bool

    public var ok: Bool { status == 0 && !timedOut }
}

/// Runs external programs with a timeout, never through a shell string.
public enum Shell {
    private final class Box: @unchecked Sendable {
        var data = Data()
    }

    public static func run(
        _ executable: String,
        _ arguments: [String],
        timeout: TimeInterval = 30,
        currentDirectory: URL? = nil,
        environment: [String: String]? = nil
    ) -> ShellResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let currentDirectory { process.currentDirectoryURL = currentDirectory }
        if let environment { process.environment = environment }

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }

        do {
            try process.run()
        } catch {
            return ShellResult(status: -1, stdout: "", stderr: error.localizedDescription, timedOut: false)
        }

        // Drain both pipes concurrently so a chatty child never blocks on a full buffer.
        let out = Box(), err = Box()
        let readers = DispatchGroup()
        readers.enter()
        DispatchQueue.global().async {
            out.data = outPipe.fileHandleForReading.readDataToEndOfFile()
            readers.leave()
        }
        readers.enter()
        DispatchQueue.global().async {
            err.data = errPipe.fileHandleForReading.readDataToEndOfFile()
            readers.leave()
        }

        var timedOut = false
        if finished.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            process.terminate()
            if finished.wait(timeout: .now() + 2) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
            }
        }
        // A grandchild may keep the pipes open; don't hang on it.
        _ = readers.wait(timeout: .now() + 3)

        return ShellResult(
            status: timedOut ? -2 : process.terminationStatus,
            stdout: String(decoding: out.data, as: UTF8.self),
            stderr: String(decoding: err.data, as: UTF8.self),
            timedOut: timedOut
        )
    }
}
