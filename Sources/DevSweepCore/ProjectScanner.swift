import Foundation

/// A rebuildable folder inside a project (node_modules, target, .venv...).
public struct ArtifactRule: Sendable {
    public var dirName: String
    public var label: String
    /// At least one of these must sit next to the folder, proving what it belongs to.
    public var markers: [String]
    /// A file that must exist inside the folder.
    public var requiredInside: String?
    public var baseRisk: RiskLevel
    public var explanation: String
    public var regenerate: String
}

/// Which manifest and lock files each scanned project folder contains.
public struct ProjectIndex: Sendable {
    public var files: [URL: Set<String>] = [:]

    public init(files: [URL: Set<String>] = [:]) { self.files = files }

    public func projects(using lockfiles: [String]) -> [URL] {
        files.filter { !$0.value.isDisjoint(with: lockfiles) }.map(\.key).sorted { $0.path < $1.path }
    }
}

public struct FoundArtifact: Sendable, Hashable {
    public var url: URL
    public var ruleIndex: Int
    public var project: URL { url.deletingLastPathComponent() }
}

public enum ProjectScanner {
    public static let rules: [ArtifactRule] = [
        ArtifactRule(dirName: "node_modules", label: "node_modules", markers: ["package.json"], baseRisk: .safe,
                     explanation: "Installed JavaScript dependencies.",
                     regenerate: "Run npm, pnpm, yarn or bun install in the project."),
        ArtifactRule(dirName: ".next", label: "Next.js build", markers: ["package.json"], baseRisk: .safe,
                     explanation: "Next.js build output and cache.", regenerate: "Rebuilt by next dev or next build."),
        ArtifactRule(dirName: ".nuxt", label: "Nuxt build", markers: ["package.json"], baseRisk: .safe,
                     explanation: "Nuxt build output.", regenerate: "Rebuilt by nuxt dev or nuxt build."),
        ArtifactRule(dirName: ".svelte-kit", label: "SvelteKit build", markers: ["package.json"], baseRisk: .safe,
                     explanation: "SvelteKit generated files.", regenerate: "Rebuilt by vite dev or build."),
        ArtifactRule(dirName: ".turbo", label: "Turborepo cache", markers: ["package.json", "turbo.json"], baseRisk: .safe,
                     explanation: "Turborepo task cache.", regenerate: "Rebuilt on the next turbo run."),
        ArtifactRule(dirName: ".parcel-cache", label: "Parcel cache", markers: ["package.json"], baseRisk: .safe,
                     explanation: "Parcel bundler cache.", regenerate: "Rebuilt on the next build."),
        ArtifactRule(dirName: "target", label: "Rust build", markers: ["Cargo.toml"], baseRisk: .safe,
                     explanation: "Rust compiler output.", regenerate: "Rebuilt by cargo build (can take a while)."),
        ArtifactRule(dirName: ".venv", label: "Python virtualenv", markers: [], requiredInside: "pyvenv.cfg", baseRisk: .review,
                     explanation: "A Python virtual environment with installed packages.",
                     regenerate: "Recreate it and reinstall the project's requirements."),
        ArtifactRule(dirName: "venv", label: "Python virtualenv", markers: [], requiredInside: "pyvenv.cfg", baseRisk: .review,
                     explanation: "A Python virtual environment with installed packages.",
                     regenerate: "Recreate it and reinstall the project's requirements."),
        ArtifactRule(dirName: "build", label: "Gradle build", markers: ["build.gradle", "build.gradle.kts"], baseRisk: .safe,
                     explanation: "Gradle build output.", regenerate: "Rebuilt by the next Gradle build."),
        ArtifactRule(dirName: ".gradle", label: "Gradle project cache", markers: ["settings.gradle", "settings.gradle.kts", "build.gradle", "build.gradle.kts"], baseRisk: .safe,
                     explanation: "Per-project Gradle cache.", regenerate: "Rebuilt by the next Gradle build."),
        ArtifactRule(dirName: ".dart_tool", label: "Dart tool cache", markers: ["pubspec.yaml"], baseRisk: .safe,
                     explanation: "Dart and Flutter build cache.", regenerate: "Rebuilt by flutter pub get."),
        ArtifactRule(dirName: "Pods", label: "CocoaPods", markers: ["Podfile"], baseRisk: .review,
                     explanation: "Installed CocoaPods dependencies.", regenerate: "Run pod install."),
    ]

    /// Files recorded in the project index.
    static let indexedFiles: Set<String> = [
        "package.json", "package-lock.json", "pnpm-lock.yaml", "yarn.lock", "bun.lockb", "bun.lock",
        "Cargo.toml", "Cargo.lock", "go.sum", "pom.xml", "build.gradle", "build.gradle.kts",
        "uv.lock", "poetry.lock", "pixi.lock", "Pipfile.lock", "requirements.txt", "pyproject.toml",
        "Podfile.lock", "pubspec.yaml", ".nvmrc",
    ]

    static let pythonRequirementFiles = ["requirements.txt", "pyproject.toml", "uv.lock", "poetry.lock", "Pipfile.lock", "Pipfile", "setup.py", "environment.yml"]

    /// Walks the roots without following symbolic links.
    public static func scan(roots: [URL], maxDepth: Int = 8, isCancelled: () -> Bool = { false }) -> (ProjectIndex, [FoundArtifact]) {
        let fm = FileManager.default
        var byName: [String: [Int]] = [:]
        for (i, r) in rules.enumerated() { byName[r.dirName, default: []].append(i) }

        var index = ProjectIndex()
        var found: [FoundArtifact] = []
        var seen = Set<String>()

        for root in roots {
            guard let e = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsPackageDescendants],
                errorHandler: { _, _ in true }
            ) else { continue }

            var n = 0
            for case let url as URL in e {
                n += 1
                if n % 1024 == 0, isCancelled() { break }
                let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                if values?.isSymbolicLink == true { continue }
                let name = url.lastPathComponent

                guard values?.isDirectory == true else {
                    if indexedFiles.contains(name) {
                        index.files[url.deletingLastPathComponent().standardizedFileURL, default: []].insert(name)
                    }
                    continue
                }

                if e.level > maxDepth { e.skipDescendants(); continue }

                if let candidates = byName[name] {
                    let parent = url.deletingLastPathComponent()
                    if let i = candidates.first(where: { matches(rules[$0], dir: url, parent: parent) }),
                       seen.insert(url.standardizedFileURL.path).inserted {
                        found.append(FoundArtifact(url: url.standardizedFileURL, ruleIndex: i))
                        e.skipDescendants()
                        continue
                    }
                }
                // Never descend into dependency trees, VCS data or other hidden folders.
                if name == "node_modules" || name.hasPrefix(".") { e.skipDescendants() }
            }
        }
        return (index, found.sorted { $0.url.path < $1.url.path })
    }

    static func matches(_ rule: ArtifactRule, dir: URL, parent: URL) -> Bool {
        let fm = FileManager.default
        if let inside = rule.requiredInside, !fm.fileExists(atPath: dir.appendingPathComponent(inside).path) { return false }
        if rule.markers.isEmpty { return true }
        return rule.markers.contains { fm.fileExists(atPath: parent.appendingPathComponent($0).path) }
    }

    /// Turns found artifacts into items with project-level checks.
    public static func items(
        _ found: [FoundArtifact],
        snapshot: SystemSnapshot,
        staleDays: Int,
        now: Date = Date()
    ) -> [CleanupItem] {
        let git = snapshot.which("git") ?? "/usr/bin/git"
        var activityCache: [URL: Date?] = [:]

        return found.map { artifact in
            let rule = rules[artifact.ruleIndex]
            let project = artifact.project
            var checks: [Check] = []
            var baseRisk = rule.baseRisk

            // Is the project still being worked on?
            let activity: Date?
            if let cached = activityCache[project] {
                activity = cached
            } else {
                activity = lastActivity(of: project, artifactNames: Set(rules.map(\.dirName)), git: git)
                activityCache[project] = activity
            }
            if let activity {
                let days = Age.days(since: activity, now: now)
                if days >= staleDays {
                    checks.append(Check(.pass, "Project untouched for \(days) days"))
                } else {
                    checks.append(Check(.warn, "Active project (last change \(Age.describe(activity, now: now))); reinstall before running it"))
                }
            }

            // Git: committed files must never be removed.
            checks.append(contentsOf: gitChecks(artifact.url, project: project, git: git))

            // Something running from inside the project.
            let running = snapshot.openFiles(under: project).filter { $0.descriptor == "cwd" }
            if !running.isEmpty {
                checks.append(Check(.warn, "\(SystemSnapshot.describe(running)) running in this project"))
            }

            if rule.requiredInside == "pyvenv.cfg" {
                let fm = FileManager.default
                let reqs = pythonRequirementFiles.filter { fm.fileExists(atPath: project.appendingPathComponent($0).path) }
                if let first = reqs.first {
                    checks.append(Check(.pass, "Can be rebuilt from \(first)"))
                } else {
                    baseRisk = .caution
                    checks.append(Check(.warn, "No requirements file found; you may not be able to rebuild this environment"))
                }
            }

            return CleanupItem(
                id: "artifact:" + artifact.url.path,
                name: "\(project.lastPathComponent) · \(rule.label)",
                category: .projectArtifacts,
                paths: [artifact.url],
                explanation: rule.explanation,
                regenerate: rule.regenerate,
                baseRisk: baseRisk,
                checks: checks
            )
        }
    }

    static func gitChecks(_ dir: URL, project: URL, git: String) -> [Check] {
        guard isInsideGitRepo(project) else {
            return [Check(.info, "Not in a git repository")]
        }
        let name = dir.lastPathComponent + "/"
        let ignored = Shell.run(git, ["-C", project.path, "check-ignore", "-q", name], timeout: 10)
        if ignored.status == 0 { return [Check(.pass, "Ignored by git; not part of your source code")] }

        let tracked = Shell.run(git, ["-C", project.path, "ls-files", "--", name], timeout: 20)
        if !tracked.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return [Check(.block, "Contains files committed to git")]
        }
        if ignored.status == 1 {
            return [Check(.warn, "Not listed in .gitignore")]
        }
        return [Check(.info, "Could not ask git about this folder")]
    }

    static func isInsideGitRepo(_ dir: URL) -> Bool {
        let fm = FileManager.default
        var current = dir.standardizedFileURL
        while current.path != "/" {
            if fm.fileExists(atPath: current.appendingPathComponent(".git").path) { return true }
            current = current.deletingLastPathComponent()
        }
        return false
    }

    /// Newest of: last commit, and modification of the project's own top-level files.
    static func lastActivity(of project: URL, artifactNames: Set<String>, git: String) -> Date? {
        var newest: Date?
        func bump(_ d: Date?) { if let d, d > (newest ?? .distantPast) { newest = d } }

        if isInsideGitRepo(project) {
            let r = Shell.run(git, ["-C", project.path, "log", "-1", "--format=%ct"], timeout: 10)
            if r.ok, let t = TimeInterval(r.stdout.trimmingCharacters(in: .whitespacesAndNewlines)) {
                bump(Date(timeIntervalSince1970: t))
            }
        }
        let fm = FileManager.default
        let entries = (try? fm.contentsOfDirectory(at: project, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        // Lockfiles change when dependencies are installed, which is not "working on" the project.
        let ignored = artifactNames.union([".git", ".DS_Store", "package-lock.json", "pnpm-lock.yaml", "yarn.lock", "bun.lockb", "bun.lock"])
        for entry in entries where !ignored.contains(entry.lastPathComponent) {
            bump(try? entry.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
        }
        return newest
    }
}
