import XCTest
@testable import DevSweepCore

final class PathSafetyTests: XCTestCase {
    func testAllowsCacheInsideLibrary() throws {
        let home = try TempHome()
        let cache = try home.dir("Library/Caches/pnpm")
        XCTAssertEqual(PathSafety.check(cache, home: home.url), .allowed)
    }

    func testRefusesHomeAndTopLevelFolders() throws {
        let home = try TempHome()
        try home.dir("Desktop")
        XCTAssertFalse(PathSafety.check(home.url, home: home.url).isAllowed)
        XCTAssertFalse(PathSafety.check(home.url.appendingPathComponent("Desktop"), home: home.url).isAllowed)
    }

    func testRefusesProtectedFolders() throws {
        let home = try TempHome()
        let caches = try home.dir("Library/Caches")
        let key = try home.file(".ssh/keys/id_ed25519")
        let icloud = try home.dir("Library/Mobile Documents/com~apple~CloudDocs/x")
        XCTAssertFalse(PathSafety.check(caches, home: home.url).isAllowed)
        XCTAssertFalse(PathSafety.check(key, home: home.url).isAllowed)
        XCTAssertFalse(PathSafety.check(icloud, home: home.url).isAllowed)
    }

    func testRefusesOutsideHome() throws {
        let home = try TempHome()
        let other = try TempHome()
        let elsewhere = try other.dir("a/b")
        XCTAssertFalse(PathSafety.check(elsewhere, home: home.url).isAllowed)
    }

    func testRefusesSymlink() throws {
        let home = try TempHome()
        let real = try home.dir("projects/real")
        let link = home.url.appendingPathComponent("projects/link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        XCTAssertEqual(PathSafety.check(link, home: home.url), .refused("Path is a symbolic link"))
    }

    func testRefusesEscapeThroughSymlinkedParent() throws {
        let home = try TempHome()
        let outside = try TempHome()
        try outside.dir("victim/data")
        let link = home.url.appendingPathComponent("escape")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside.url.appendingPathComponent("victim"))
        let target = link.appendingPathComponent("data")
        XCTAssertEqual(PathSafety.check(target, home: home.url), .refused("Path is outside your home folder"))
    }

    func testRefusesGitRepository() throws {
        let home = try TempHome()
        let repo = try home.dir("Library/Caches/oops")
        try home.dir("Library/Caches/oops/.git")
        XCTAssertEqual(PathSafety.check(repo, home: home.url), .refused("Contains a git repository"))
    }

    func testRefusesMissingPath() throws {
        let home = try TempHome()
        XCTAssertFalse(PathSafety.check(home.url.appendingPathComponent("a/b"), home: home.url).isAllowed)
    }
}

final class RiskTests: XCTestCase {
    func testWarnRaisesSafeToReview() {
        var item = CleanupItem(id: "x", name: "x", category: .packageCaches, paths: [], explanation: "", regenerate: "", baseRisk: .safe)
        item.checks = [Check(.warn, "careful")]
        item.finalizeRisk()
        XCTAssertEqual(item.risk, .review)
    }

    func testOrphanedLowersToSafe() {
        var item = CleanupItem(id: "x", name: "x", category: .mlModels, paths: [], explanation: "", regenerate: "", baseRisk: .review)
        item.orphaned = true
        item.finalizeRisk()
        XCTAssertEqual(item.risk, .safe)
    }

    func testBlockIsReported() {
        var item = CleanupItem(id: "x", name: "x", category: .mlModels, paths: [], explanation: "", regenerate: "", baseRisk: .safe)
        item.checks = [Check(.pass, "fine"), Check(.block, "in use")]
        item.finalizeRisk()
        XCTAssertTrue(item.isBlocked)
        XCTAssertEqual(item.checks.first?.status, .block)
    }
}
