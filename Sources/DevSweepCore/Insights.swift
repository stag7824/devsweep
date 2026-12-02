import Foundation

public struct DiskSpace: Codable, Sendable, Hashable {
    public var free: Int64
    public var total: Int64

    public static func of(_ url: URL) -> DiskSpace? {
        guard let v = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeTotalCapacityKey]),
              let free = v.volumeAvailableCapacity, let total = v.volumeTotalCapacity else { return nil }
        return DiskSpace(free: Int64(free), total: Int64(total))
    }
}

/// Findings that are not cleanup items: Spotlight noise, iCloud sync, disk space.
public enum Insights {
    public static func disk(home: URL) -> [Insight] {
        guard let d = DiskSpace.of(home), d.total > 0 else { return [] }
        let pct = Int(Double(d.free) / Double(d.total) * 100)
        return [Insight(
            id: "disk", kind: .disk, severity: pct < 10 ? .warn : .info,
            title: "\(ByteFormat.string(d.free)) free of \(ByteFormat.string(d.total))",
            detail: pct < 10 ? "Less than 10% free. macOS slows down and updates can fail when the disk is this full." : "\(pct)% of your disk is free."
        )]
    }

    /// Explains how iCloud Desktop & Documents sync treats each scan root.
    public static func icloud(roots: [URL], home: URL) -> [Insight] {
        let fm = FileManager.default
        let cloudDocs = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        let syncing = ["Desktop", "Documents"].filter {
            (try? fm.destinationOfSymbolicLink(atPath: cloudDocs.appendingPathComponent($0).path)) != nil
                || fm.fileExists(atPath: cloudDocs.appendingPathComponent($0).path)
        }
        guard !syncing.isEmpty else { return [] }

        return roots.compactMap { root in
            let rel = root.path.replacingOccurrences(of: home.path + "/", with: "")
            guard let top = rel.split(separator: "/").first.map(String.init), syncing.contains(top) else { return nil }
            let comps = rel.split(separator: "/").dropFirst()
            if comps.contains(where: { $0.hasSuffix(".nosync") }) {
                return Insight(
                    id: "icloud-\(root.path)", kind: .icloud, severity: .info,
                    title: "\(root.lastPathComponent) is excluded from iCloud",
                    detail: "Its name ends in .nosync, so nothing inside uploads. Finder may still show a cloud icon on the items inside; that is a stale status left by iCloud and is harmless.",
                    path: root
                )
            }
            return Insight(
                id: "icloud-\(root.path)", kind: .icloud, severity: .warn,
                title: "\(root.lastPathComponent) syncs to iCloud",
                detail: "Your \(top) folder syncs to iCloud, so node_modules, build output and virtualenvs here upload too. Rename the folder to \(root.lastPathComponent).nosync to keep it local, or move it outside \(top).",
                path: root
            )
        }
    }

    /// Counts how many files in large dependency folders show up in Spotlight search.
    public static func spotlight(items: [CleanupItem], limit: Int = 12, minimumFiles: Int = 200) -> [Insight] {
        let candidates = items
            .filter { if case .removePaths = $0.action { return $0.size.allocated > 100_000_000 } else { return false } }
            .sorted { $0.size.allocated > $1.size.allocated }
            .prefix(limit)

        var results: [Insight] = []
        for item in candidates {
            for path in item.paths {
                let r = Shell.run("/usr/bin/mdfind", ["-onlyin", path.path, "-count", "kMDItemFSName == \"*\""], timeout: 20)
                guard r.ok, let count = Int(r.stdout.trimmingCharacters(in: .whitespacesAndNewlines)), count >= minimumFiles else { continue }
                results.append(Insight(
                    id: "spotlight-\(path.path)", kind: .spotlight, severity: .warn,
                    title: "\(count.formatted()) files from \(item.name) appear in search",
                    detail: "Spotlight indexes this folder, so its files clutter search results. Add it in System Settings → Spotlight → Search Privacy, or clean it up.",
                    path: path
                ))
            }
        }
        return results
    }
}
