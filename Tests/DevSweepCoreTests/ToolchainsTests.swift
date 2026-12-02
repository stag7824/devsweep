import XCTest
@testable import DevSweepCore

final class ToolchainsTests: XCTestCase {
    func testVersionParsingAndSorting() throws {
        let home = try TempHome()
        for v in ["v20.19.5", "v9.1.0", "v22.17.0", "not-a-version"] { try home.dir(".nvm/versions/node/\(v)") }
        XCTAssertEqual(Toolchains.installedVersions(in: home.url.appendingPathComponent(".nvm/versions/node")),
                       ["v9.1.0", "v20.19.5", "v22.17.0"])
    }

    func testAliasResolution() throws {
        let home = try TempHome()
        let aliasDir = try home.dir(".nvm/alias")
        try home.file(".nvm/alias/lts/jod", contents: "v22.17.0\n")
        let installed = ["v20.19.5", "v22.1.0", "v22.17.0", "v26.4.0"]

        XCTAssertEqual(Toolchains.resolveAlias("22", installed: installed, aliasDir: aliasDir).version, "v22.17.0")
        XCTAssertEqual(Toolchains.resolveAlias("v20.19.5", installed: installed, aliasDir: aliasDir).version, "v20.19.5")
        XCTAssertEqual(Toolchains.resolveAlias("lts/jod", installed: installed, aliasDir: aliasDir).version, "v22.17.0")
        XCTAssertEqual(Toolchains.resolveAlias("node", installed: installed, aliasDir: aliasDir).version, "v26.4.0")

        let unknown = Toolchains.resolveAlias("lts/nope", installed: installed, aliasDir: aliasDir)
        XCTAssertEqual(unknown.version, "v26.4.0")
        XCTAssertTrue(unknown.guessed, "falls back to protecting the newest version")
        XCTAssertFalse(Toolchains.newestMatching("2", installed: ["v22.1.0"]) != nil, "22 must not match a spec of 2")
    }

    func testNodeItemsBlockDefaultAndActiveAndWarnOnGlobals() throws {
        let home = try TempHome()
        try home.file(".nvm/alias/default", contents: "22")
        try home.file(".nvm/versions/node/v20.19.5/bin/node")
        try home.file(".nvm/versions/node/v20.19.5/lib/node_modules/npm/package.json")
        try home.file(".nvm/versions/node/v22.17.0/bin/node")
        try home.file(".nvm/versions/node/v26.4.0/lib/node_modules/typescript/package.json")
        try home.file(".nvm/versions/node/v26.4.0/lib/node_modules/@angular/cli/package.json")
        let active = try home.file(".nvm/versions/node/v26.4.0/bin/node")
        chmod(active.path, 0o755)

        let snapshot = SystemSnapshot(
            home: home.url, searchPath: [active.deletingLastPathComponent().path],
            processes: [], openFiles: [], openFilesKnown: true
        )
        let items = Toolchains.nodeItems(home: home.url, snapshot: snapshot, projects: ProjectIndex())
        let byVersion = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0) })

        XCTAssertFalse(try XCTUnwrap(byVersion["Node v20.19.5 (nvm)"]).isBlocked)
        XCTAssertTrue(try XCTUnwrap(byVersion["Node v22.17.0 (nvm)"]).isBlocked)
        let v26 = try XCTUnwrap(byVersion["Node v26.4.0 (nvm)"])
        XCTAssertTrue(v26.isBlocked)
        XCTAssertTrue(v26.checks.contains { $0.message.contains("@angular/cli") && $0.message.contains("typescript") })
    }

    func testNvmrcPinning() throws {
        let home = try TempHome()
        let project = try home.dir("code/app")
        try home.file("code/app/.nvmrc", contents: "20\n")
        let index = ProjectIndex(files: [project: [".nvmrc"]])
        XCTAssertEqual(Toolchains.pinningProjects(version: "v20.19.5", projects: index), [project])
        XCTAssertEqual(Toolchains.pinningProjects(version: "v22.17.0", projects: index), [])
    }

    func testDockerSizeParsing() {
        XCTAssertEqual(Toolchains.parseDockerSize("1.5GB (45%)"), 1_500_000_000)
        XCTAssertEqual(Toolchains.parseDockerSize("512.5MB"), 512_500_000)
        XCTAssertEqual(Toolchains.parseDockerSize("3kB"), 3_000)
        XCTAssertEqual(Toolchains.parseDockerSize("0B"), 0)
        XCTAssertNil(Toolchains.parseDockerSize("lots"))
    }
}
