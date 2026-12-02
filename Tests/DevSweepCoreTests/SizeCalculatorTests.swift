import XCTest
@testable import DevSweepCore

final class SizeCalculatorTests: XCTestCase {
    func testCountsFilesAndBytes() throws {
        let home = try TempHome()
        try home.file("cache/a.bin", bytes: 100_000)
        try home.file("cache/sub/b.bin", bytes: 50_000)
        let info = SizeCalculator.measure([home.url.appendingPathComponent("cache")])
        XCTAssertEqual(info.fileCount, 2)
        XCTAssertGreaterThanOrEqual(info.allocated, 150_000)
        XCTAssertEqual(info.allocated, info.reclaimable)
        XCTAssertNotNil(info.newestModification)
    }

    func testHardLinkFromOutsideIsNotReclaimable() throws {
        let home = try TempHome()
        let stored = try home.file("store/pkg.js", bytes: 200_000)
        let project = try home.dir("project/node_modules")
        try FileManager.default.linkItem(at: stored, to: project.appendingPathComponent("pkg.js"))

        let store = SizeCalculator.measure([home.url.appendingPathComponent("store")])
        XCTAssertGreaterThanOrEqual(store.allocated, 200_000)
        XCTAssertLessThan(store.reclaimable, 200_000, "the project still links to the file")

        let both = SizeCalculator.measure([home.url.appendingPathComponent("store"), project])
        XCTAssertGreaterThanOrEqual(both.reclaimable, 200_000, "all links are inside the selection")
        XCTAssertEqual(both.fileCount, 2)
    }

    func testHardLinksInsideAreCountedOnce() throws {
        let home = try TempHome()
        let a = try home.file("cache/a.bin", bytes: 300_000)
        try FileManager.default.linkItem(at: a, to: home.url.appendingPathComponent("cache/b.bin"))
        let info = SizeCalculator.measure([home.url.appendingPathComponent("cache")])
        XCTAssertLessThan(info.allocated, 600_000)
        XCTAssertEqual(info.allocated, info.reclaimable)
    }

    func testDoesNotFollowSymlinks() throws {
        let home = try TempHome()
        let big = try home.dir("elsewhere")
        try home.file("elsewhere/huge.bin", bytes: 1_000_000)
        let cache = try home.dir("cache")
        try FileManager.default.createSymbolicLink(at: cache.appendingPathComponent("link"), withDestinationURL: big)
        let info = SizeCalculator.measure([cache])
        XCTAssertLessThan(info.allocated, 100_000)
    }

    func testMissingPathIsZero() {
        let info = SizeCalculator.measure([URL(fileURLWithPath: "/nonexistent/\(UUID().uuidString)")])
        XCTAssertEqual(info.allocated, 0)
        XCTAssertEqual(info.fileCount, 0)
    }
}
