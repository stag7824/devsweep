import AppKit
import DevSweepCore
import Foundation
import Observation

enum SidebarSection: Hashable {
    case overview
    case category(ItemCategory)
    case insights
}

enum CleaningState {
    case idle
    case confirming
    case running(done: Int, total: Int, current: String)
    case finished(CleanReport)
}

@MainActor
@Observable
final class AppModel {
    var roots: [URL] { didSet { save() } }
    var staleDays: Int { didSet { save() } }
    var mode: CleanMode { didSet { save() } }

    var result: ScanResult?
    var selection: Set<String> = []
    var sidebar: SidebarSection = .overview
    var isScanning = false
    var status = ""
    var cleaning: CleaningState = .idle

    private let defaults = UserDefaults.standard

    init() {
        let saved = (defaults.stringArray(forKey: "roots") ?? []).map { URL(fileURLWithPath: $0) }
        roots = saved.isEmpty ? SweepScanner.suggestedRoots() : saved
        let days = defaults.integer(forKey: "staleDays")
        staleDays = days > 0 ? days : 30
        mode = CleanMode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .trash
    }

    private func save() {
        defaults.set(roots.map(\.path), forKey: "roots")
        defaults.set(staleDays, forKey: "staleDays")
        defaults.set(mode.rawValue, forKey: "mode")
    }

    // MARK: Derived

    var items: [CleanupItem] { result?.items ?? [] }

    func items(in category: ItemCategory) -> [CleanupItem] {
        items.filter { $0.category == category }
    }

    var selectedItems: [CleanupItem] {
        items.filter { selection.contains($0.id) }
    }

    var selectedBytes: Int64 { selectedItems.reduce(0) { $0 + $1.size.reclaimable } }

    func total(_ filter: (CleanupItem) -> Bool) -> Int64 {
        items.filter(filter).reduce(0) { $0 + $1.size.reclaimable }
    }

    var isCleaningSheetShown: Bool {
        get { if case .idle = cleaning { return false } else { return true } }
        set { if !newValue { cleaning = .idle } }
    }

    // MARK: Selection

    func toggle(_ item: CleanupItem) {
        guard !item.isBlocked else { return }
        if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
    }

    func selectAll(risk: RiskLevel, in category: ItemCategory? = nil) {
        for item in items where !item.isBlocked && item.risk == risk && (category == nil || item.category == category) {
            selection.insert(item.id)
        }
    }

    func deselectAll(in category: ItemCategory? = nil) {
        for item in items where category == nil || item.category == category {
            selection.remove(item.id)
        }
    }

    // MARK: Actions

    func scan() {
        guard !isScanning else { return }
        isScanning = true
        status = "Starting…"
        selection = []
        let options = ScanOptions(roots: roots, staleDays: staleDays)
        Task.detached(priority: .userInitiated) {
            let result = SweepScanner().scan(options) { message in
                Task { @MainActor in self.status = message }
            }
            await MainActor.run {
                self.result = result
                self.isScanning = false
                self.status = ""
            }
        }
    }

    func confirmClean() {
        guard !selection.isEmpty else { return }
        cleaning = .confirming
    }

    func clean() {
        let items = selectedItems
        let mode = mode
        cleaning = .running(done: 0, total: items.count, current: "")
        Task.detached(priority: .userInitiated) {
            let report = Cleaner().clean(items, mode: mode) { done, total, current in
                Task { @MainActor in
                    if case .running = self.cleaning {
                        self.cleaning = .running(done: done, total: total, current: current)
                    }
                }
            }
            await MainActor.run { self.finish(report) }
        }
    }

    private func finish(_ report: CleanReport) {
        let cleaned = Set(report.outcomes.filter { $0.status == .cleaned }.map(\.id))
        result?.items.removeAll { cleaned.contains($0.id) }
        if let disk = report.diskAfter { result?.disk = disk }
        selection.subtract(cleaned)
        cleaning = .finished(report)
    }

    // MARK: Finder and Settings

    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openSpotlightSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Spotlight-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    func openTrash() {
        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
    }
}
