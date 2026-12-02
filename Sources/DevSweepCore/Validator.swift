import Foundation

/// Checks that apply to every item, run at scan time and again right before cleaning.
public enum Validator {
    /// Safety checks that can block an item.
    public static func safetyChecks(for item: CleanupItem, snapshot: SystemSnapshot, home: URL) -> [Check] {
        var checks: [Check] = []

        if case .removePaths = item.action {
            for path in item.paths {
                if case .refused(let reason) = PathSafety.check(path, home: home) {
                    checks.append(Check(.block, "Refused by the safety guard: \(reason)"))
                }
            }
        }

        for matcher in item.blockingProcesses {
            let running = snapshot.running(matcher)
            if !running.isEmpty {
                let name = matcher.hasSuffix(".app") ? String(matcher.dropLast(4)) : matcher
                checks.append(Check(.block, "Quit \(name) first (it is running)"))
            }
        }

        // Command-based items manage their own files (Docker always holds its disk image open).
        // When a blocking app is already reported, its open files would only repeat that.
        let appBlocked = checks.contains { $0.message.hasPrefix("Quit ") }
        if case .removePaths = item.action, !appBlocked {
            if snapshot.openFilesKnown {
                let open = item.paths.flatMap { snapshot.openFiles(under: $0) }
                if open.isEmpty {
                    checks.append(Check(.pass, "No app has files open inside it"))
                } else {
                    checks.append(Check(.block, "In use by \(SystemSnapshot.describe(open))"))
                }
            } else {
                checks.append(Check(.info, "Could not check for open files"))
            }
        }
        return checks
    }

    /// Checks that need the measured size.
    public static func sizeChecks(for item: CleanupItem, staleDays: Int, now: Date = Date()) -> [Check] {
        var checks: [Check] = []
        let size = item.size

        if case .removePaths = item.action, size.allocated > 0,
           Double(size.reclaimable) < Double(size.allocated) * 0.9 {
            checks.append(Check(.info, "Partly hard-linked from other folders: frees about \(ByteFormat.string(size.reclaimable)) of \(ByteFormat.string(size.allocated))"))
        }

        if item.category != .projectArtifacts, item.category != .toolchains, let newest = size.newestModification {
            let days = Age.days(since: newest, now: now)
            if days >= staleDays {
                checks.append(Check(.pass, "Not written to in \(days) days"))
            } else if days <= 2 {
                checks.append(Check(.info, "Last written \(Age.describe(newest, now: now))"))
            }
        }
        return checks
    }

    /// Re-validates an item right before cleaning. Returns why it must be skipped, or nil.
    public static func preflight(_ item: CleanupItem, snapshot: SystemSnapshot, home: URL) -> String? {
        let fm = FileManager.default
        switch item.action {
        case .removePaths:
            let existing = item.paths.filter { path in
                var st = stat()
                return lstat(path.path, &st) == 0
            }
            if existing.isEmpty { return "Already gone" }
        case .command(let spec):
            if !fm.isExecutableFile(atPath: spec.executable) { return "\(spec.executable) is no longer installed" }
        }
        if let block = safetyChecks(for: item, snapshot: snapshot, home: home).first(where: { $0.status == .block }) {
            return block.message
        }
        if let block = item.checks.first(where: { $0.status == .block }) {
            return block.message
        }
        return nil
    }
}
