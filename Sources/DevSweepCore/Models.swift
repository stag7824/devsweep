import Foundation

/// How much thought an item needs before it is removed.
public enum RiskLevel: Int, Codable, Sendable, Comparable, CaseIterable {
    /// Regenerates automatically; nothing of yours is lost.
    case safe = 0
    /// Regenerates, but costs a big download or a reinstall step.
    case review = 1
    /// May hold something that cannot be recreated automatically.
    case caution = 2

    public static func < (lhs: RiskLevel, rhs: RiskLevel) -> Bool { lhs.rawValue < rhs.rawValue }

    public var label: String {
        switch self {
        case .safe: return "Safe"
        case .review: return "Review"
        case .caution: return "Caution"
        }
    }
}

public enum ItemCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case packageCaches
    case buildCaches
    case mlModels
    case containers
    case toolchains
    case projectArtifacts
    case appCaches

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .packageCaches: return "Package caches"
        case .buildCaches: return "Build & IDE caches"
        case .mlModels: return "AI models"
        case .containers: return "Containers"
        case .toolchains: return "Toolchain versions"
        case .projectArtifacts: return "Project artifacts"
        case .appCaches: return "Browser & app caches"
        }
    }

    public var symbol: String {
        switch self {
        case .packageCaches: return "shippingbox"
        case .buildCaches: return "hammer"
        case .mlModels: return "brain"
        case .containers: return "cube.transparent"
        case .toolchains: return "wrench.and.screwdriver"
        case .projectArtifacts: return "folder.badge.gearshape"
        case .appCaches: return "globe"
        }
    }
}

/// One finding from validation.
public struct Check: Codable, Sendable, Hashable {
    public enum Status: Int, Codable, Sendable, Comparable {
        /// Evidence that removal is fine.
        case pass = 0
        /// Worth knowing; does not change the risk.
        case info = 1
        /// Raises a safe item to review.
        case warn = 2
        /// The item must not be removed right now.
        case block = 3

        public static func < (lhs: Status, rhs: Status) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public var status: Status
    public var message: String

    public init(_ status: Status, _ message: String) {
        self.status = status
        self.message = message
    }
}

/// A command that cleans more correctly than deleting files (e.g. `brew cleanup`).
public struct CommandSpec: Codable, Sendable, Hashable {
    public var executable: String
    public var arguments: [String]

    public init(executable: String, arguments: [String]) {
        self.executable = executable
        self.arguments = arguments
    }

    public var display: String { ([URL(fileURLWithPath: executable).lastPathComponent] + arguments).joined(separator: " ") }
}

public enum CleanupAction: Codable, Sendable, Hashable {
    /// Remove `paths` (to the Trash or permanently).
    case removePaths
    /// Run a command; `paths` are only measured.
    case command(CommandSpec)
}

/// Disk usage of an item, hard-link aware.
public struct SizeInfo: Codable, Sendable, Hashable {
    /// Bytes allocated on disk by everything inside, each file counted once.
    public var allocated: Int64 = 0
    /// Bytes that would actually be freed: excludes files hard-linked from outside the item.
    public var reclaimable: Int64 = 0
    public var fileCount: Int = 0
    /// Newest modification time found inside.
    public var newestModification: Date?

    public init(allocated: Int64 = 0, reclaimable: Int64 = 0, fileCount: Int = 0, newestModification: Date? = nil) {
        self.allocated = allocated
        self.reclaimable = reclaimable
        self.fileCount = fileCount
        self.newestModification = newestModification
    }
}

public struct CleanupItem: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var category: ItemCategory
    /// What gets removed (or measured, for command actions).
    public var paths: [URL]
    public var action: CleanupAction
    /// What this is, in plain words.
    public var explanation: String
    /// How it comes back if needed.
    public var regenerate: String
    public var baseRisk: RiskLevel
    public var risk: RiskLevel
    public var checks: [Check]
    public var size: SizeInfo
    /// Processes that must not be running when this is cleaned (app bundle names or binary names).
    public var blockingProcesses: [String]
    /// Set by checks that show the data is orphaned (its tool is gone).
    public var orphaned: Bool
    /// True when the size was filled in by the rule itself and must not be re-measured.
    public var measured: Bool = false

    public init(
        id: String,
        name: String,
        category: ItemCategory,
        paths: [URL],
        action: CleanupAction = .removePaths,
        explanation: String,
        regenerate: String,
        baseRisk: RiskLevel,
        checks: [Check] = [],
        size: SizeInfo = SizeInfo(),
        blockingProcesses: [String] = [],
        orphaned: Bool = false
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.paths = paths
        self.action = action
        self.explanation = explanation
        self.regenerate = regenerate
        self.baseRisk = baseRisk
        self.risk = baseRisk
        self.checks = checks
        self.size = size
        self.blockingProcesses = blockingProcesses
        self.orphaned = orphaned
    }

    public var isBlocked: Bool { checks.contains { $0.status == .block } }

    /// Recomputes `risk` from the base risk and the checks.
    public mutating func finalizeRisk() {
        var r = baseRisk
        if orphaned { r = min(r, .safe) }
        if checks.contains(where: { $0.status == .warn }) { r = max(r, .review) }
        risk = r
        checks.sort { $0.status > $1.status }
    }

    public var displayPath: String {
        guard let first = paths.first else { return "" }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var p = first.path
        if p.hasPrefix(home) { p = "~" + p.dropFirst(home.count) }
        return paths.count > 1 ? "\(p) (+\(paths.count - 1) more)" : p
    }
}

public struct Insight: Codable, Sendable, Identifiable, Hashable {
    public enum Kind: String, Codable, Sendable { case spotlight, icloud, disk }
    public var id: String
    public var kind: Kind
    public var severity: Check.Status
    public var title: String
    public var detail: String
    /// A folder the user can act on (reveal in Finder, add to Spotlight privacy).
    public var path: URL?

    public init(id: String, kind: Kind, severity: Check.Status, title: String, detail: String, path: URL? = nil) {
        self.id = id
        self.kind = kind
        self.severity = severity
        self.title = title
        self.detail = detail
        self.path = path
    }
}

public enum ByteFormat {
    public static func string(_ bytes: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        return f.string(fromByteCount: bytes)
    }
}

public enum Age {
    public static func days(since date: Date, now: Date = Date()) -> Int {
        max(0, Int(now.timeIntervalSince(date) / 86_400))
    }

    public static func describe(_ date: Date, now: Date = Date()) -> String {
        let d = days(since: date, now: now)
        switch d {
        case 0: return "today"
        case 1: return "yesterday"
        case ..<60: return "\(d) days ago"
        case ..<730: return "\(d / 30) months ago"
        default: return "\(d / 365) years ago"
        }
    }
}
