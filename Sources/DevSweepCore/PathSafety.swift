import Foundation

/// The last line of defence: decides whether a path may ever be removed,
/// regardless of what any rule says.
public enum PathSafety {
    public enum Verdict: Equatable, Sendable {
        case allowed
        case refused(String)

        public var isAllowed: Bool { self == .allowed }
    }

    /// Folders that are never removed themselves (their contents may be).
    static let protectedExact: [String] = [
        "Library", "Library/Caches", "Library/Application Support", "Library/Containers",
        "Library/Group Containers", "Library/Developer", "Library/Developer/Xcode",
        "Library/Logs", "Library/Preferences",
        ".cache", ".config", ".local", ".local/share",
        "Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music", "Public", "Applications",
    ]

    /// Folders whose entire contents are off limits.
    static let protectedTrees: [String] = [
        ".ssh", ".gnupg", ".aws", ".kube", ".docker",
        "Library/Keychains", "Library/Mobile Documents", "Library/CloudStorage",
        "Library/Mail", "Library/Messages", "Library/Photos", "Library/Containers",
        "Library/Group Containers", "Library/Preferences", ".Trash",
    ]

    public static func check(_ url: URL, home: URL) -> Verdict {
        let fm = FileManager.default
        guard url.path.hasPrefix("/") else { return .refused("Path is not absolute") }

        let homePath = home.resolvingSymlinksInPath().standardizedFileURL.path

        // Resolve symlinks in the parents only: the item itself must not be a link.
        let standardized = url.standardizedFileURL
        let parent = standardized.deletingLastPathComponent().resolvingSymlinksInPath()
        let resolved = parent.appendingPathComponent(standardized.lastPathComponent).path

        var st = stat()
        guard lstat(resolved, &st) == 0 else { return .refused("Path does not exist") }
        if (st.st_mode & S_IFMT) == S_IFLNK { return .refused("Path is a symbolic link") }

        guard resolved.hasPrefix(homePath + "/") else { return .refused("Path is outside your home folder") }

        let relative = String(resolved.dropFirst(homePath.count + 1))
        let components = relative.split(separator: "/")
        if components.count < 2 { return .refused("Top-level folders of your home are never removed") }

        if protectedExact.contains(relative) { return .refused("\(relative) is a system folder") }
        for tree in protectedTrees where relative == tree || relative.hasPrefix(tree + "/") {
            return .refused("Anything inside ~/\(tree) is protected")
        }

        // A git repository is source code, not a cache.
        if (st.st_mode & S_IFMT) == S_IFDIR,
           fm.fileExists(atPath: resolved + "/.git") {
            return .refused("Contains a git repository")
        }
        return .allowed
    }
}
