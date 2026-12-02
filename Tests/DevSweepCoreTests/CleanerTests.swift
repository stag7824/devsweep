import XCTest
@testable import DevSweepCore

final class CleanerTests: XCTestCase {
    private func cleaner(_ home: TempHome, openFiles: [OpenFile] = [], processes: [RunningProcess] = []) -> Cleaner {
        let c = Cleaner(home: home.url, logDirectory: home.url.appendingPathComponent("logs")) {
            SystemSnapshot(home: home.url, searchPath: [], processes: processes, openFiles: openFiles, openFilesKnown: true)
        }
        c.settleDelay = 0
        return c
    }

    private func item(_ paths: [URL], id: String = "x", blocking: [String] = []) -> CleanupItem {
        CleanupItem(id: id, name: id, category: .packageCaches, paths: paths, explanation: "", regenerate: "",
                    baseRisk: .safe, blockingProcesses: blocking)
    }

    func testPermanentDeleteIncludingReadOnlyFiles() throws {
        let home = try TempHome()
        let cache = try home.dir("go/pkg/mod")
        try home.file("go/pkg/mod/example.com/a@v1/a.go")
        _ = Shell.run("/bin/chmod", ["-R", "a-w", cache.appendingPathComponent("example.com").path])

        let report = cleaner(home).clean([item([cache])], mode: .permanent)
        XCTAssertEqual(report.outcomes.first?.status, .cleaned, report.outcomes.first?.message ?? "")
        XCTAssertFalse(FileManager.default.fileExists(atPath: cache.path))
        XCTAssertNotNil(report.logFile)
        XCTAssertTrue(FileManager.default.fileExists(atPath: report.logFile!.path))
    }

    func testSkipsWhenFilesAreOpen() throws {
        let home = try TempHome()
        let cache = try home.dir("Library/Caches/thing")
        try home.file("Library/Caches/thing/data.bin")
        let open = OpenFile(pid: 7, command: "node", descriptor: "3r", path: cache.appendingPathComponent("data.bin").path)

        let report = cleaner(home, openFiles: [open]).clean([item([cache])], mode: .permanent)
        XCTAssertEqual(report.outcomes.first?.status, .skipped)
        XCTAssertTrue(report.outcomes.first?.message.contains("node") == true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: cache.path))
    }

    func testSkipsWhenBlockingAppIsRunning() throws {
        let home = try TempHome()
        let cache = try home.dir("Library/Developer/Xcode/DerivedData")
        let xcode = RunningProcess(pid: 9, executable: "/Applications/Xcode.app/Contents/MacOS/Xcode")

        let report = cleaner(home, processes: [xcode]).clean([item([cache], blocking: ["Xcode.app"])], mode: .permanent)
        XCTAssertEqual(report.outcomes.first?.status, .skipped)
        XCTAssertEqual(report.outcomes.first?.message, "Quit Xcode first (it is running)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: cache.path))
    }

    func testRefusesProtectedAndSymlinkedPaths() throws {
        let home = try TempHome()
        let caches = try home.dir("Library/Caches")
        let real = try home.dir("code/real")
        let link = home.url.appendingPathComponent("code/link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

        let report = cleaner(home).clean([item([caches], id: "a"), item([link], id: "b")], mode: .permanent)
        XCTAssertEqual(report.outcomes.map(\.status), [.skipped, .skipped])
        XCTAssertTrue(FileManager.default.fileExists(atPath: caches.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: real.path))
    }

    func testSkipsItemsBlockedAtScanTime() throws {
        let home = try TempHome()
        let dir = try home.dir("code/app/node_modules")
        var blocked = item([dir])
        blocked.checks = [Check(.block, "Contains files committed to git")]
        let report = cleaner(home).clean([blocked], mode: .permanent)
        XCTAssertEqual(report.outcomes.first?.message, "Contains files committed to git")
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.path))
    }

    func testAlreadyGone() throws {
        let home = try TempHome()
        let report = cleaner(home).clean([item([home.url.appendingPathComponent("Library/Caches/none")])], mode: .permanent)
        XCTAssertEqual(report.outcomes.first?.message, "Already gone")
    }

    func testCommandAction() throws {
        let home = try TempHome()
        let dir = try home.dir("Library/Caches/Homebrew")
        var cmd = item([dir])
        cmd.action = .command(CommandSpec(executable: "/usr/bin/true", arguments: []))
        var failing = item([dir], id: "y")
        failing.action = .command(CommandSpec(executable: "/usr/bin/false", arguments: []))

        let report = cleaner(home).clean([cmd, failing], mode: .permanent)
        XCTAssertEqual(report.outcomes.map(\.status), [.cleaned, .failed])
    }
}
