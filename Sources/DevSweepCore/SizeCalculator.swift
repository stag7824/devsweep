import Foundation

/// Measures what an item occupies on disk and what removing it would really free.
///
/// Package managers like pnpm hard-link files from their store into projects, so a
/// folder can look like 8 GB while deleting it frees much less. A file only frees
/// space when every one of its links is inside the item being removed.
public enum SizeCalculator {
    private struct Inode: Hashable {
        let device: Int32
        let inode: UInt64
    }

    private struct LinkTally {
        let links: Int
        var seen: Int
        let bytes: Int64
    }

    public static func measure(_ urls: [URL], isCancelled: () -> Bool = { false }) -> SizeInfo {
        var info = SizeInfo()
        var counted = Set<Inode>()
        var shared: [Inode: LinkTally] = [:]
        var newest: time_t = 0

        func visit(_ path: String) {
            var st = stat()
            guard lstat(path, &st) == 0 else { return }
            let key = Inode(device: st.st_dev, inode: st.st_ino)
            let bytes = Int64(st.st_blocks) * 512
            let type = st.st_mode & S_IFMT
            if st.st_mtimespec.tv_sec > newest { newest = st.st_mtimespec.tv_sec }

            if type == S_IFREG { info.fileCount += 1 }

            if type == S_IFREG && st.st_nlink > 1 {
                if var tally = shared[key] {
                    tally.seen += 1
                    shared[key] = tally
                } else {
                    shared[key] = LinkTally(links: Int(st.st_nlink), seen: 1, bytes: bytes)
                    info.allocated += bytes
                }
                return
            }
            guard counted.insert(key).inserted else { return }
            info.allocated += bytes
            info.reclaimable += bytes
        }

        for url in urls {
            let root = url.path
            var st = stat()
            guard lstat(root, &st) == 0 else { continue }
            visit(root)
            guard (st.st_mode & S_IFMT) == S_IFDIR else { continue }

            // The enumerator does not follow symbolic links into directories.
            guard let e = FileManager.default.enumerator(
                at: url,
                includingPropertiesForKeys: nil,
                options: [],
                errorHandler: { _, _ in true }
            ) else { continue }
            var n = 0
            for case let child as URL in e {
                visit(child.path)
                n += 1
                if n % 2048 == 0, isCancelled() { break }
            }
        }

        for tally in shared.values where tally.seen >= tally.links {
            info.reclaimable += tally.bytes
        }
        if newest > 0 { info.newestModification = Date(timeIntervalSince1970: TimeInterval(newest)) }
        return info
    }
}
