import Foundation

public struct RunningProcess: Sendable, Hashable {
    public var pid: Int32
    /// Full executable path as reported by `ps`.
    public var executable: String

    public var name: String { URL(fileURLWithPath: executable).lastPathComponent }
}

public struct OpenFile: Sendable, Hashable {
    public var pid: Int32
    public var command: String
    /// lsof file descriptor field: "cwd", "txt", "3r"...
    public var descriptor: String
    public var path: String
}

/// What is running and open on the machine at one moment.
public struct SystemSnapshot: Sendable {
    public var home: URL
    public var searchPath: [String]
    public var processes: [RunningProcess]
    public var openFiles: [OpenFile]
    /// False when lsof could not be run; open-file checks then report that instead of passing.
    public var openFilesKnown: Bool

    public init(home: URL, searchPath: [String], processes: [RunningProcess], openFiles: [OpenFile], openFilesKnown: Bool) {
        self.home = home
        self.searchPath = searchPath
        self.processes = processes
        self.openFiles = openFiles
        self.openFilesKnown = openFilesKnown
    }

    public static func capture(home: URL, includeOpenFiles: Bool = true) -> SystemSnapshot {
        let ps = Shell.run("/bin/ps", ["-axo", "pid=,comm="], timeout: 10)
        var openFiles: [OpenFile] = []
        var known = false
        if includeOpenFiles {
            let lsof = Shell.run("/usr/sbin/lsof", ["-n", "-P", "-w", "-F", "pcfn"], timeout: 45)
            // lsof exits 1 when some processes could not be inspected; output is still valid.
            if !lsof.timedOut, !lsof.stdout.isEmpty {
                openFiles = parseLsof(lsof.stdout)
                known = true
            }
        }
        return SystemSnapshot(
            home: home,
            searchPath: loginSearchPath(home: home),
            processes: parsePs(ps.stdout),
            openFiles: openFiles,
            openFilesKnown: known
        )
    }

    // MARK: Queries

    /// Finds a tool the way the user's terminal would.
    public func which(_ tool: String) -> String? {
        let fm = FileManager.default
        for dir in searchPath {
            let candidate = (dir as NSString).appendingPathComponent(tool)
            if fm.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }

    /// `matcher` is an app bundle name ("Docker.app") or a binary name ("ollama").
    public func running(_ matcher: String) -> [RunningProcess] {
        processes.filter { Self.matches($0.executable, matcher) }
    }

    static func matches(_ executable: String, _ matcher: String) -> Bool {
        if matcher.hasSuffix(".app") {
            return executable.contains("/\(matcher)/Contents/MacOS/")
        }
        return URL(fileURLWithPath: executable).lastPathComponent == matcher
    }

    /// Files held open (or working directories) inside `url`.
    public func openFiles(under url: URL) -> [OpenFile] {
        let prefix = url.resolvingSymlinksInPath().path
        let plain = url.path
        return openFiles.filter { f in
            for p in [prefix, plain] where f.path == p || f.path.hasPrefix(p + "/") { return true }
            return false
        }
    }

    /// One-line summary such as "node (pid 412), Code Helper (pid 99)".
    public static func describe(_ files: [OpenFile], limit: Int = 3) -> String {
        var seen = Set<Int32>()
        var parts: [String] = []
        for f in files where seen.insert(f.pid).inserted {
            parts.append("\(f.command) (pid \(f.pid))")
        }
        let shown = parts.prefix(limit).joined(separator: ", ")
        return parts.count > limit ? "\(shown) and \(parts.count - limit) more" : shown
    }

    // MARK: Parsing

    static func parsePs(_ output: String) -> [RunningProcess] {
        output.split(separator: "\n").compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard let space = trimmed.firstIndex(of: " "),
                  let pid = Int32(trimmed[..<space]) else { return nil }
            let exe = trimmed[space...].trimmingCharacters(in: .whitespaces)
            return exe.isEmpty ? nil : RunningProcess(pid: pid, executable: exe)
        }
    }

    static func parseLsof(_ output: String) -> [OpenFile] {
        var result: [OpenFile] = []
        var pid: Int32 = 0
        var command = ""
        var fd = ""
        for line in output.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let tag = line.first else { continue }
            let value = String(line.dropFirst())
            switch tag {
            case "p": pid = Int32(value) ?? 0; command = ""; fd = ""
            case "c": command = value
            case "f": fd = value
            case "n":
                if value.hasPrefix("/") {
                    result.append(OpenFile(pid: pid, command: command, descriptor: fd, path: value))
                }
            default: break
            }
        }
        return result
    }

    /// The PATH a login shell would have (GUI apps get a minimal one).
    static func loginSearchPath(home: URL) -> [String] {
        let shell = ProcessInfo.processInfo.environment["SHELL"].flatMap { $0.isEmpty ? nil : $0 } ?? "/bin/zsh"
        let marker = "__DEVSWEEP_PATH__"
        let r = Shell.run(shell, ["-ilc", "printf '\(marker)%s' \"$PATH\""], timeout: 8)
        var dirs: [String] = []
        if let range = r.stdout.range(of: marker, options: .backwards) {
            let tail = r.stdout[range.upperBound...].split(separator: "\n").first.map(String.init) ?? ""
            dirs = tail.split(separator: ":").map(String.init)
        }
        let fallback = [
            "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin",
            home.appendingPathComponent(".cargo/bin").path,
            home.appendingPathComponent(".local/bin").path,
            home.appendingPathComponent("go/bin").path,
            "/usr/local/go/bin",
            "/Applications/Docker.app/Contents/Resources/bin",
        ]
        for d in fallback where !dirs.contains(d) { dirs.append(d) }
        return dirs
    }
}
