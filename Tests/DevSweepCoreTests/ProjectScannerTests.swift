import XCTest
@testable import DevSweepCore

final class ProjectScannerTests: XCTestCase {
    private func emptySnapshot(_ home: URL) -> SystemSnapshot {
        SystemSnapshot(home: home, searchPath: ["/usr/bin", "/opt/homebrew/bin"], processes: [], openFiles: [], openFilesKnown: true)
    }

    func testFindsArtifactsWithMarkersOnly() throws {
        let home = try TempHome()
        try home.file("code/web/package.json", contents: "{}")
        try home.file("code/web/node_modules/left-pad/index.js")
        try home.file("code/web/node_modules/left-pad/node_modules/x/index.js")
        try home.file("code/web/.next/cache/a")
        try home.file("code/rust/Cargo.toml", contents: "")
        try home.file("code/rust/target/debug/app")
        try home.file("code/notrust/target/thing")            // no Cargo.toml: keep
        try home.file("code/orphan/node_modules/a/index.js")  // no package.json: keep
        try home.file("code/py/.venv/pyvenv.cfg", contents: "home = /usr/bin")
        try home.file("code/py/requirements.txt", contents: "requests")
        try home.file("code/fakevenv/.venv/random")           // no pyvenv.cfg: keep

        let (index, found) = ProjectScanner.scan(roots: [home.url.appendingPathComponent("code")])
        let names = found.map { $0.url.path.replacingOccurrences(of: home.url.path + "/code/", with: "") }
        XCTAssertEqual(Set(names), ["web/node_modules", "web/.next", "rust/target", "py/.venv"])
        XCTAssertEqual(index.projects(using: ["Cargo.toml"]).map(\.lastPathComponent), ["rust"])
    }

    func testDoesNotFollowSymlinkLoops() throws {
        let home = try TempHome()
        let code = try home.dir("code")
        try home.file("code/app/package.json", contents: "{}")
        try home.file("code/app/node_modules/a.js")
        try FileManager.default.createSymbolicLink(at: code.appendingPathComponent("app/loop"), withDestinationURL: code)
        let (_, found) = ProjectScanner.scan(roots: [code])
        XCTAssertEqual(found.count, 1)
    }

    func testRespectsDepthLimit() throws {
        let home = try TempHome()
        try home.file("code/a/b/c/d/e/package.json", contents: "{}")
        try home.file("code/a/b/c/d/e/node_modules/x.js")
        XCTAssertEqual(ProjectScanner.scan(roots: [home.url.appendingPathComponent("code")], maxDepth: 3).1.count, 0)
        XCTAssertEqual(ProjectScanner.scan(roots: [home.url.appendingPathComponent("code")], maxDepth: 8).1.count, 1)
    }

    func testGitChecks() throws {
        let home = try TempHome()
        let repo = try home.dir("code/app")
        try home.file("code/app/package.json", contents: "{}")
        try home.file("code/app/node_modules/a.js")
        try home.file("code/app/vendored/package.json", contents: "{}")
        try home.file("code/app/vendored/node_modules/committed.js")
        try home.file("code/app/.gitignore", contents: "/node_modules/\n")
        _ = Shell.run("/usr/bin/git", ["-C", repo.path, "init", "-q"])
        _ = Shell.run("/usr/bin/git", ["-C", repo.path, "add", "-f", "vendored/node_modules/committed.js"])

        let ignored = ProjectScanner.gitChecks(repo.appendingPathComponent("node_modules"), project: repo, git: "/usr/bin/git")
        XCTAssertEqual(ignored.first?.status, .pass)

        let vendored = repo.appendingPathComponent("vendored")
        let tracked = ProjectScanner.gitChecks(vendored.appendingPathComponent("node_modules"), project: vendored, git: "/usr/bin/git")
        XCTAssertEqual(tracked.first?.status, .block)
    }

    func testItemsFlagActiveProjectsAndMissingRequirements() throws {
        let home = try TempHome()
        try home.file("code/web/package.json", contents: "{}")
        try home.file("code/web/node_modules/a.js")
        try home.file("code/py/.venv/pyvenv.cfg", contents: "")
        try home.file("code/py/main.py", contents: "print(1)")

        let (_, found) = ProjectScanner.scan(roots: [home.url.appendingPathComponent("code")])
        var items = ProjectScanner.items(found, snapshot: emptySnapshot(home.url), staleDays: 30)
        for i in items.indices { items[i].finalizeRisk() }

        let web = try XCTUnwrap(items.first { $0.name.hasPrefix("web") })
        XCTAssertEqual(web.risk, .review, "files were just created, so the project is active")

        let py = try XCTUnwrap(items.first { $0.name.hasPrefix("py") })
        XCTAssertEqual(py.risk, .caution)

        let later = Date().addingTimeInterval(90 * 86_400)
        var stale = ProjectScanner.items(found, snapshot: emptySnapshot(home.url), staleDays: 30, now: later)
        for i in stale.indices { stale[i].finalizeRisk() }
        XCTAssertEqual(stale.first { $0.name.hasPrefix("web") }?.risk, .safe)
    }
}
