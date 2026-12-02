import DevSweepCore
import Foundation

let usage = """
devsweep-cli: find and clean developer disk usage, with validation.

USAGE
  devsweep-cli scan  [--root DIR]... [--stale-days N] [--no-spotlight] [--json]
  devsweep-cli clean [--root DIR]... (--safe | --id ID...) [--permanent] [--yes]

  scan    List what can be cleaned, with every check that was run.
  clean   Re-validate and clean the chosen items. Without --yes this is a dry run.
          --safe       every item rated Safe and not blocked
          --id ID      a specific item (repeatable; IDs come from `scan`)
          --permanent  delete instead of moving to the Trash

  With no --root, folders like ~/Code, ~/Projects or ~/Desktop/Coding are scanned.
"""

var args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first, ["scan", "clean"].contains(command) else {
    print(usage)
    exit(args.isEmpty || args.first == "--help" || args.first == "-h" ? 0 : 2)
}
args.removeFirst()

var roots: [URL] = []
var ids: [String] = []
var staleDays = 30
var json = false, safe = false, permanent = false, yes = false, spotlight = true

var i = 0
func value() -> String {
    i += 1
    guard i < args.count else { FileHandle.standardError.write(Data("missing value for \(args[i - 1])\n".utf8)); exit(2) }
    return args[i]
}
while i < args.count {
    switch args[i] {
    case "--root": roots.append(URL(fileURLWithPath: (value() as NSString).expandingTildeInPath).standardizedFileURL)
    case "--stale-days": staleDays = Int(value()) ?? 30
    case "--id": ids.append(value())
    case "--json": json = true
    case "--safe": safe = true
    case "--permanent": permanent = true
    case "--yes": yes = true
    case "--no-spotlight": spotlight = false
    default:
        FileHandle.standardError.write(Data("unknown option \(args[i])\n\n\(usage)\n".utf8))
        exit(2)
    }
    i += 1
}

if roots.isEmpty { roots = SweepScanner.suggestedRoots() }
let interactive = isatty(STDERR_FILENO) == 1
@Sendable func status(_ s: String) {
    guard interactive, !json else { return }
    FileHandle.standardError.write(Data("\r\u{1B}[2K\(s)".utf8))
}

let scanner = SweepScanner()
let result = scanner.scan(
    ScanOptions(roots: roots, staleDays: staleDays, checkSpotlight: command == "scan" && spotlight),
    progress: { status($0) }
)
status("")

func symbol(_ s: Check.Status) -> String {
    switch s {
    case .pass: return "✓"
    case .info: return "·"
    case .warn: return "!"
    case .block: return "✗"
    }
}

func pad(_ s: String, _ n: Int) -> String { s.count >= n ? s : s + String(repeating: " ", count: n - s.count) }

if command == "scan" {
    if json {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        FileHandle.standardOutput.write(try encoder.encode(result))
        print()
        exit(0)
    }
    print("Scanned \(roots.map { $0.path }.joined(separator: ", ")) in \(String(format: "%.1f", result.duration))s\n")
    for category in ItemCategory.allCases {
        let items = result.items.filter { $0.category == category }
        guard !items.isEmpty else { continue }
        print("\(category.title.uppercased())")
        for item in items {
            let tag = item.isBlocked ? "BLOCKED" : item.risk.label.uppercased()
            print("  \(pad(ByteFormat.string(item.size.reclaimable), 10)) \(pad(tag, 8)) \(item.name)  [\(item.id)]")
            print("  \(String(repeating: " ", count: 20))\(item.displayPath)")
            for check in item.checks { print("  \(String(repeating: " ", count: 20))\(symbol(check.status)) \(check.message)") }
        }
        print()
    }
    if !result.insights.isEmpty {
        print("INSIGHTS")
        for insight in result.insights { print("  \(symbol(insight.severity)) \(insight.title)\n      \(insight.detail)") }
        print()
    }
    let cleanable = result.items.filter { !$0.isBlocked }
    print("Total: \(ByteFormat.string(result.total { !$0.isBlocked })) in \(cleanable.count) items · Safe: \(ByteFormat.string(result.total { !$0.isBlocked && $0.risk == .safe }))")
    exit(0)
}

// clean
let selected = result.items.filter { item in
    !item.isBlocked && (ids.contains(item.id) || (safe && item.risk == .safe))
}
let unknown = ids.filter { id in !result.items.contains { $0.id == id } }
for id in unknown { print("No item with id \(id)") }
let blocked = result.items.filter { ids.contains($0.id) && $0.isBlocked }
for item in blocked { print("Skipping \(item.name): \(item.checks.first { $0.status == .block }?.message ?? "blocked")") }

guard !selected.isEmpty else {
    print(safe || !ids.isEmpty ? "Nothing to clean." : "Choose items with --safe or --id (see `devsweep-cli scan`).")
    exit(0)
}

let mode: CleanMode = permanent ? .permanent : .trash
print("\(yes ? "Cleaning" : "Would clean") \(selected.count) items (\(ByteFormat.string(selected.reduce(0) { $0 + $1.size.reclaimable }))), \(mode.title.lowercased()):")
for item in selected { print("  \(pad(ByteFormat.string(item.size.reclaimable), 10)) \(item.name)") }
guard yes else {
    print("\nDry run. Add --yes to clean.")
    exit(0)
}

let report = Cleaner().clean(selected, mode: mode) { done, total, name in status("[\(done)/\(total)] \(name)") }
status("")
print()
for o in report.outcomes { print("  \(o.status == .cleaned ? "✓" : o.status == .skipped ? "–" : "✗") \(o.name): \(o.message)") }
print("\nFree space: \(ByteFormat.string(report.diskBefore?.free ?? 0)) → \(ByteFormat.string(report.diskAfter?.free ?? 0))")
if mode == .trash { print("Items are in the Trash; space is freed when you empty it.") }
if let log = report.logFile { print("Log: \(log.path)") }
exit(report.count(.failed) > 0 ? 1 : 0)
