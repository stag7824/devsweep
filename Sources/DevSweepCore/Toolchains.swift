import Foundation

public enum Toolchains {
    // MARK: Node versions (nvm, fnm)

    public static func nodeItems(home: URL, snapshot: SystemSnapshot, projects: ProjectIndex) -> [CleanupItem] {
        var items: [CleanupItem] = []
        items += nvmItems(home: home, snapshot: snapshot, projects: projects)
        items += fnmItems(home: home, snapshot: snapshot, projects: projects)
        return items
    }

    static func nvmItems(home: URL, snapshot: SystemSnapshot, projects: ProjectIndex) -> [CleanupItem] {
        let nvm = home.appendingPathComponent(".nvm")
        let versionsDir = nvm.appendingPathComponent("versions/node")
        let versions = installedVersions(in: versionsDir)
        guard !versions.isEmpty else { return [] }

        let aliasValue = (try? String(contentsOf: nvm.appendingPathComponent("alias/default"), encoding: .utf8))
        let resolved = resolveAlias(aliasValue, installed: versions, aliasDir: nvm.appendingPathComponent("alias"))

        return versions.map { v in
            makeNodeItem(
                version: v, manager: "nvm", dir: versionsDir.appendingPathComponent(v),
                isDefault: v == resolved.version, defaultWasGuessed: resolved.guessed,
                snapshot: snapshot, projects: projects
            )
        }
    }

    static func fnmItems(home: URL, snapshot: SystemSnapshot, projects: ProjectIndex) -> [CleanupItem] {
        let roots = [
            home.appendingPathComponent(".local/share/fnm"),
            home.appendingPathComponent("Library/Application Support/fnm"),
        ]
        for root in roots {
            let versionsDir = root.appendingPathComponent("node-versions")
            let versions = installedVersions(in: versionsDir)
            guard !versions.isEmpty else { continue }
            let defaultLink = root.appendingPathComponent("aliases/default")
            let target = (try? FileManager.default.destinationOfSymbolicLink(atPath: defaultLink.path)) ?? ""
            let defaultVersion = versions.first { target.contains("/\($0)/") || target.hasSuffix("/\($0)") }
            return versions.map { v in
                makeNodeItem(
                    version: v, manager: "fnm", dir: versionsDir.appendingPathComponent(v),
                    isDefault: v == (defaultVersion ?? versions.last), defaultWasGuessed: defaultVersion == nil,
                    snapshot: snapshot, projects: projects
                )
            }
        }
        return []
    }

    static func makeNodeItem(
        version: String, manager: String, dir: URL,
        isDefault: Bool, defaultWasGuessed: Bool,
        snapshot: SystemSnapshot, projects: ProjectIndex
    ) -> CleanupItem {
        var checks: [Check] = []
        if isDefault {
            checks.append(Check(.block, defaultWasGuessed
                ? "Treated as your default version (the \(manager) default could not be read)"
                : "Your \(manager) default version"))
        }
        if let active = snapshot.which("node"), active.hasPrefix(dir.path + "/") {
            checks.append(Check(.block, "The node your terminal uses right now"))
        }

        let globals = globalPackages(in: dir)
        if globals.isEmpty {
            checks.append(Check(.pass, "No globally installed packages"))
        } else {
            let list = globals.prefix(4).joined(separator: ", ") + (globals.count > 4 ? " and \(globals.count - 4) more" : "")
            checks.append(Check(.warn, "Global packages installed here: \(list)"))
        }

        let pinned = pinningProjects(version: version, projects: projects)
        if !pinned.isEmpty {
            checks.append(Check(.warn, "Pinned by .nvmrc in \(pinned.prefix(3).map(\.lastPathComponent).joined(separator: ", "))"))
        }

        let running = snapshot.processes.filter { $0.executable.hasPrefix(dir.path + "/") }
        if !running.isEmpty {
            checks.append(Check(.block, "In use by \(running.count) running process\(running.count == 1 ? "" : "es")"))
        }

        return CleanupItem(
            id: "\(manager)-node-\(version)",
            name: "Node \(version) (\(manager))",
            category: .toolchains,
            paths: [dir],
            explanation: "A Node.js version installed with \(manager).",
            regenerate: "Run `\(manager) install \(version.dropFirst())` to get it back.",
            baseRisk: .safe,
            checks: checks
        )
    }

    static func installedVersions(in dir: URL) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { parse($0) != nil }.sorted { parse($0)!.lexicographicallyPrecedes(parse($1)!) }
    }

    /// "v22.17.0" -> [22, 17, 0]
    static func parse(_ v: String) -> [Int]? {
        guard v.hasPrefix("v") else { return nil }
        let parts = v.dropFirst().split(separator: ".").map { Int($0) }
        guard parts.count == 3, parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.map { $0! }
    }

    /// Resolves an nvm alias ("22", "v22.1.0", "lts/*", "node") to an installed version.
    static func resolveAlias(_ raw: String?, installed: [String], aliasDir: URL) -> (version: String?, guessed: Bool) {
        var value = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        for _ in 0..<6 {
            if value.isEmpty { break }
            if value == "node" || value == "stable" { return (installed.last, false) }
            if let match = newestMatching(value, installed: installed) { return (match, false) }
            let next = aliasDir.appendingPathComponent(value)
            guard let content = try? String(contentsOf: next, encoding: .utf8) else { break }
            value = content.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (installed.last, true)
    }

    static func newestMatching(_ spec: String, installed: [String]) -> String? {
        let s = spec.hasPrefix("v") ? String(spec.dropFirst()) : spec
        guard !s.isEmpty, s.first!.isNumber else { return nil }
        return installed.last { v in
            let bare = String(v.dropFirst())
            return bare == s || bare.hasPrefix(s + ".")
        }
    }

    static func globalPackages(in dir: URL) -> [String] {
        let modules = dir.appendingPathComponent("lib/node_modules")
        let fm = FileManager.default
        var result: [String] = []
        for name in (try? fm.contentsOfDirectory(atPath: modules.path)) ?? [] where !name.hasPrefix(".") {
            if name.hasPrefix("@") {
                for sub in (try? fm.contentsOfDirectory(atPath: modules.appendingPathComponent(name).path)) ?? [] where !sub.hasPrefix(".") {
                    result.append("\(name)/\(sub)")
                }
            } else if !["npm", "corepack"].contains(name) {
                result.append(name)
            }
        }
        return result.sorted()
    }

    static func pinningProjects(version: String, projects: ProjectIndex) -> [URL] {
        projects.projects(using: [".nvmrc"]).filter { project in
            guard let spec = try? String(contentsOf: project.appendingPathComponent(".nvmrc"), encoding: .utf8) else { return false }
            return newestMatching(spec.trimmingCharacters(in: .whitespacesAndNewlines), installed: [version]) != nil
        }
    }

    // MARK: Docker

    public static func dockerItem(home: URL, snapshot: SystemSnapshot) -> CleanupItem? {
        let data = home.appendingPathComponent("Library/Containers/com.docker.docker/Data/vms")
        guard FileManager.default.fileExists(atPath: data.path) else { return nil }

        var item = CleanupItem(
            id: "docker",
            name: "Docker images & build cache",
            category: .containers,
            paths: [data],
            explanation: "Stopped containers, unused images, unused networks and build cache inside Docker's disk image.",
            regenerate: "Images are pulled or rebuilt when you next need them. Volumes are kept.",
            baseRisk: .review
        )
        item.size = SizeCalculator.measure([data])
        item.size.reclaimable = 0
        item.measured = true

        guard let docker = snapshot.which("docker") else {
            item.checks.append(Check(.block, "Docker CLI not found. To remove Docker completely, use Troubleshoot → Uninstall in Docker Desktop"))
            return item
        }
        let info = Shell.run(docker, ["info", "--format", "{{.ServerVersion}}"], timeout: 15)
        guard info.ok else {
            item.checks.append(Check(.block, "Docker is not running; start it so it can clean its own disk image"))
            return item
        }

        item.action = .command(CommandSpec(executable: docker, arguments: ["system", "prune", "-af"]))
        let df = Shell.run(docker, ["system", "df", "--format", "{{.Type}}\t{{.Reclaimable}}"], timeout: 30)
        if df.ok {
            item.size.reclaimable = df.stdout.split(separator: "\n").reduce(Int64(0)) { sum, line in
                let cols = line.split(separator: "\t")
                guard cols.count == 2, cols[0] != "Local Volumes" else { return sum }
                return sum + (parseDockerSize(String(cols[1])) ?? 0)
            }
        }
        item.checks.append(Check(.info, "Runs `docker system prune -af`; volumes are not touched"))

        let ps = Shell.run(docker, ["ps", "-q"], timeout: 15)
        let running = ps.stdout.split(separator: "\n").count
        if running > 0 {
            item.checks.append(Check(.info, "\(running) running container\(running == 1 ? "" : "s") and \(running == 1 ? "its" : "their") images are kept"))
        }
        return item
    }

    /// Parses Docker's human sizes such as "1.23GB (45%)", "512.5MB", "0B".
    static func parseDockerSize(_ s: String) -> Int64? {
        let token = s.split(separator: " ").first.map(String.init) ?? s
        let units: [(String, Double)] = [("TB", 1e12), ("GB", 1e9), ("MB", 1e6), ("kB", 1e3), ("KB", 1e3), ("B", 1)]
        for (suffix, factor) in units where token.hasSuffix(suffix) {
            guard let n = Double(token.dropLast(suffix.count)) else { return nil }
            return Int64(n * factor)
        }
        return nil
    }
}
