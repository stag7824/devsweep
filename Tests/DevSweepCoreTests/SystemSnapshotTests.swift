import XCTest
@testable import DevSweepCore

final class SystemSnapshotTests: XCTestCase {
    func testParsePs() {
        let out = """
          1 /sbin/launchd
        412 /Applications/Docker.app/Contents/MacOS/com.docker.backend
        999 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome
        """
        let ps = SystemSnapshot.parsePs(out)
        XCTAssertEqual(ps.count, 3)
        XCTAssertEqual(ps[2].executable, "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
        XCTAssertEqual(ps[2].pid, 999)
    }

    func testProcessMatching() {
        XCTAssertTrue(SystemSnapshot.matches("/Applications/Docker.app/Contents/MacOS/com.docker.backend", "Docker.app"))
        XCTAssertTrue(SystemSnapshot.matches("/opt/homebrew/bin/ollama", "ollama"))
        XCTAssertFalse(SystemSnapshot.matches("/opt/homebrew/bin/ollama-helper", "ollama"))
        XCTAssertFalse(SystemSnapshot.matches("/Users/x/Docker.app.backup/run", "Docker.app"))
    }

    func testParseLsof() {
        let out = "p100\ncnode\nfcwd\nn/Users/me/proj\nf12r\nn/Users/me/proj/node_modules/x.js\nf13u\nnlocalhost:3000\np200\ncCode Helper\nftxt\nn/Applications/Code.app/x\n"
        let files = SystemSnapshot.parseLsof(out)
        XCTAssertEqual(files.count, 3)
        XCTAssertEqual(files[0], OpenFile(pid: 100, command: "node", descriptor: "cwd", path: "/Users/me/proj"))
        XCTAssertEqual(files[2].command, "Code Helper")
    }

    func testOpenFilesUnder() {
        let snap = SystemSnapshot(
            home: URL(fileURLWithPath: "/Users/me"),
            searchPath: [],
            processes: [],
            openFiles: [
                OpenFile(pid: 1, command: "node", descriptor: "3r", path: "/Users/me/proj/node_modules/a.js"),
                OpenFile(pid: 2, command: "vim", descriptor: "4r", path: "/Users/me/proj/node_modules_old/b"),
            ],
            openFilesKnown: true
        )
        let hits = snap.openFiles(under: URL(fileURLWithPath: "/Users/me/proj/node_modules"))
        XCTAssertEqual(hits.map(\.pid), [1])
        XCTAssertEqual(SystemSnapshot.describe(hits), "node (pid 1)")
    }
}
