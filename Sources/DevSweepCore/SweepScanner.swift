import Foundation

public struct ScanOptions: Codable, Sendable {
    public var roots: [URL]
    public var staleDays: Int
    public var maxDepth: Int
    public var checkSpotlight: Bool

    public init(roots: [URL], staleDays: Int = 30, maxDepth: Int = 8, checkSpotlight: Bool = true) {
        self.roots = roots
        self.staleDays = staleDays
        self.maxDepth = maxDepth
        self.checkSpotlight = checkSpotlight
    }
}

public struct ScanResult: Codable, Sendable {
    public var date: Date
    public var duration: TimeInterval
    public var roots: [URL]
    public var items: [CleanupItem]
    public var insights: [Insight]
    public var disk: DiskSpace?

    public func total(_ filter: (CleanupItem) -> Bool = { _ in true }) -> Int64 {
        items.filter(filter).reduce(0) { $0 + $1.size.reclaimable }
    }
}

public final class SweepScanner: @unchecked Sendable {
    public let home: URL
    /// Items smaller than this are not worth showing.
    public var minimumSize: Int64 = 1_000_000

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.home = home.resolvingSymlinksInPath()
    }

    /// Folders that look like where someone keeps code.
    public static func suggestedRoots(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        let names: Set<String> = ["code", "coding", "dev", "developer", "development", "projects", "src", "repos", "workspace", "github", "git", "sites", "work"]
        let fm = FileManager.default
        var roots: [URL] = []
        for parent in [home, home.appendingPathComponent("Desktop"), home.appendingPathComponent("Documents")] {
            for name in (try? fm.contentsOfDirectory(atPath: parent.path)) ?? [] {
                let bare = name.lowercased().replacingOccurrences(of: ".nosync", with: "")
                var isDir: ObjCBool = false
                let url = parent.appendingPathComponent(name)
                guard names.contains(bare), fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue,
                      (try? fm.destinationOfSymbolicLink(atPath: url.path)) == nil else { continue }
                roots.append(url)
            }
        }
        return roots
    }

    public func scan(_ options: ScanOptions, progress: @escaping @Sendable (String) -> Void = { _ in }) -> ScanResult {
        let started = Date()

        progress("Checking running apps and open files…")
        let snapshot = SystemSnapshot.capture(home: home)

        progress("Looking through your projects…")
        let (index, artifacts) = ProjectScanner.scan(roots: options.roots, maxDepth: options.maxDepth)

        progress("Checking known caches and toolchains…")
        var items: [CleanupItem] = []
        items += CacheCatalog.items(home: home, snapshot: snapshot, projects: index)
        items += Toolchains.nodeItems(home: home, snapshot: snapshot, projects: index)
        if let docker = Toolchains.dockerItem(home: home, snapshot: snapshot) { items.append(docker) }
        items += ProjectScanner.items(artifacts, snapshot: snapshot, staleDays: options.staleDays)

        progress("Measuring \(items.count) items…")
        let lock = NSLock()
        var measured = items
        var done = 0
        DispatchQueue.concurrentPerform(iterations: items.count) { i in
            guard !items[i].measured else { return }
            let size = SizeCalculator.measure(items[i].paths)
            lock.lock()
            measured[i].size = size
            measured[i].measured = true
            done += 1
            let n = done
            lock.unlock()
            if n % 10 == 0 { progress("Measured \(n) of \(items.count)…") }
        }

        progress("Validating…")
        items = measured.compactMap { item in
            var item = item
            guard item.size.allocated >= minimumSize || item.isBlocked else { return nil }
            item.checks += Validator.safetyChecks(for: item, snapshot: snapshot, home: home)
            item.checks += Validator.sizeChecks(for: item, staleDays: options.staleDays)
            item.finalizeRisk()
            return item
        }
        items.sort { $0.size.reclaimable > $1.size.reclaimable }

        var insights = Insights.disk(home: home) + Insights.icloud(roots: options.roots, home: home)
        if options.checkSpotlight {
            progress("Checking Spotlight…")
            insights += Insights.spotlight(items: items)
        }

        return ScanResult(
            date: Date(),
            duration: Date().timeIntervalSince(started),
            roots: options.roots,
            items: items,
            insights: insights,
            disk: DiskSpace.of(home)
        )
    }
}
