import Foundation

public enum CleanMode: String, Codable, Sendable, CaseIterable, Identifiable {
    /// Reversible: items go to the Trash and space is freed when it is emptied.
    case trash
    /// Space is freed immediately; there is no undo.
    case permanent

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .trash: return "Move to Trash"
        case .permanent: return "Delete permanently"
        }
    }
}

public struct CleanOutcome: Codable, Sendable, Identifiable, Hashable {
    public enum Status: String, Codable, Sendable { case cleaned, skipped, failed }

    public var id: String
    public var name: String
    public var status: Status
    public var message: String
    /// The scan's estimate of what this would free.
    public var expectedBytes: Int64
}

public struct CleanReport: Codable, Sendable {
    public var date: Date
    public var mode: CleanMode
    public var outcomes: [CleanOutcome]
    public var diskBefore: DiskSpace?
    public var diskAfter: DiskSpace?
    public var logFile: URL?

    /// Measured change in free space.
    public var freedBytes: Int64 {
        guard let b = diskBefore, let a = diskAfter else { return 0 }
        return max(0, a.free - b.free)
    }

    public var expectedBytes: Int64 {
        outcomes.filter { $0.status == .cleaned }.reduce(0) { $0 + $1.expectedBytes }
    }

    public func count(_ status: CleanOutcome.Status) -> Int { outcomes.filter { $0.status == status }.count }
}

public final class Cleaner: @unchecked Sendable {
    public let home: URL
    public var logDirectory: URL?
    /// APFS frees blocks asynchronously; wait this long before measuring free space.
    public var settleDelay: TimeInterval = 1.5
    private let snapshotProvider: () -> SystemSnapshot

    public init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        logDirectory: URL? = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DevSweep"),
        snapshotProvider: (() -> SystemSnapshot)? = nil
    ) {
        let home = home.resolvingSymlinksInPath()
        self.home = home
        self.logDirectory = logDirectory
        self.snapshotProvider = snapshotProvider ?? { SystemSnapshot.capture(home: home) }
    }

    public func clean(
        _ items: [CleanupItem],
        mode: CleanMode,
        progress: @escaping (_ done: Int, _ total: Int, _ current: String) -> Void = { _, _, _ in }
    ) -> CleanReport {
        progress(0, items.count, "Re-checking running apps and open files…")
        let snapshot = snapshotProvider()
        let before = DiskSpace.of(home)
        var outcomes: [CleanOutcome] = []

        for (i, item) in items.enumerated() {
            progress(i, items.count, item.name)
            outcomes.append(clean(item, mode: mode, snapshot: snapshot))
        }

        if settleDelay > 0 { Thread.sleep(forTimeInterval: settleDelay) }
        var report = CleanReport(date: Date(), mode: mode, outcomes: outcomes, diskBefore: before, diskAfter: DiskSpace.of(home))
        report.logFile = writeLog(report)
        progress(items.count, items.count, "Done")
        return report
    }

    func clean(_ item: CleanupItem, mode: CleanMode, snapshot: SystemSnapshot) -> CleanOutcome {
        var outcome = CleanOutcome(id: item.id, name: item.name, status: .skipped, message: "", expectedBytes: item.size.reclaimable)

        if let reason = Validator.preflight(item, snapshot: snapshot, home: home) {
            outcome.message = reason
            return outcome
        }

        switch item.action {
        case .removePaths:
            var failures: [String] = []
            for path in item.paths {
                var st = stat()
                guard lstat(path.path, &st) == 0 else { continue }
                do {
                    try remove(path, mode: mode)
                } catch {
                    failures.append("\(path.lastPathComponent): \(error.localizedDescription)")
                    continue
                }
                if lstat(path.path, &st) == 0 { failures.append("\(path.lastPathComponent) is still there") }
            }
            if failures.isEmpty {
                outcome.status = .cleaned
                outcome.message = mode == .trash ? "Moved to Trash" : "Deleted"
            } else {
                outcome.status = .failed
                outcome.message = failures.joined(separator: "; ")
            }

        case .command(let spec):
            let sizeBefore = SizeCalculator.measure(item.paths).allocated
            let r = Shell.run(spec.executable, spec.arguments, timeout: 1800)
            if r.ok {
                let sizeAfter = SizeCalculator.measure(item.paths).allocated
                outcome.status = .cleaned
                let freed = max(0, sizeBefore - sizeAfter)
                outcome.message = "Ran `\(spec.display)`" + (freed > 0 ? ", folder shrank by \(ByteFormat.string(freed))" : "")
                if item.id != "docker" { outcome.expectedBytes = freed }
            } else {
                outcome.status = .failed
                let err = (r.stderr.isEmpty ? r.stdout : r.stderr).split(separator: "\n").last.map(String.init) ?? ""
                outcome.message = r.timedOut ? "`\(spec.display)` timed out" : "`\(spec.display)` failed: \(err)"
            }
        }
        return outcome
    }

    func remove(_ url: URL, mode: CleanMode) throws {
        let fm = FileManager.default
        switch mode {
        case .trash:
            try fm.trashItem(at: url, resultingItemURL: nil)
        case .permanent:
            do {
                try fm.removeItem(at: url)
            } catch {
                // Some caches (Go modules) are read-only on purpose.
                _ = Shell.run("/bin/chmod", ["-R", "u+w", url.path], timeout: 300)
                try fm.removeItem(at: url)
            }
        }
    }

    func writeLog(_ report: CleanReport) -> URL? {
        guard let dir = logDirectory else { return nil }
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        let url = dir.appendingPathComponent("clean-\(f.string(from: report.date)).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(report) else { return nil }
        return (try? data.write(to: url)) != nil ? url : nil
    }
}
