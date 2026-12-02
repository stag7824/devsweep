import AppKit
import DevSweepCore

/// `--snapshot DIR`: after the scan, saves a PNG of each screen and quits.
/// Used to produce README screenshots without screen-recording permission.
@MainActor
enum Snapshotter {
    static var directory: URL? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count else { return nil }
        return URL(fileURLWithPath: (args[i + 1] as NSString).expandingTildeInPath)
    }

    static func run(model: AppModel) {
        guard let dir = directory else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var steps: [(String, SidebarSection)] = [("overview", .overview)]
        for c in ItemCategory.allCases where !model.items(in: c).isEmpty { steps.append((c.rawValue, .category(c))) }
        steps.append(("insights", .insights))

        func next(_ i: Int) {
            guard i < steps.count else { NSApp.terminate(nil); return }
            model.sidebar = steps[i].1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                save(dir.appendingPathComponent("\(steps[i].0).png"))
                next(i + 1)
            }
        }
        next(0)
    }

    static func save(_ url: URL) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }),
              let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
