import Foundation

/// A known developer cache at a fixed location under the home folder.
public struct CacheRule: Sendable {
    public var id: String
    public var name: String
    public var category: ItemCategory
    /// Paths relative to home; the ones that exist become the item.
    public var paths: [String]
    public var baseRisk: RiskLevel
    public var explanation: String
    public var regenerate: String
    /// Binary that owns the data. If it is not installed, the data is a leftover.
    public var tool: String?
    /// Lockfiles that show a project uses this cache.
    public var lockfiles: [String] = []
    /// Must be quit before cleaning.
    public var blockingProcesses: [String] = []
    /// Cleans with this command (via `tool`) instead of deleting, when the tool exists.
    public var commandArguments: [String]?
    public var note: String?
}

public enum CacheCatalog {
    public static let rules: [CacheRule] = [
        // MARK: JavaScript
        CacheRule(
            id: "pnpm-store", name: "pnpm store", category: .packageCaches,
            paths: ["Library/pnpm/store", ".local/share/pnpm/store", ".pnpm-store"],
            baseRisk: .safe,
            explanation: "Every package pnpm has downloaded. Projects hard-link into it.",
            regenerate: "pnpm downloads packages again on the next install.",
            tool: "pnpm", lockfiles: ["pnpm-lock.yaml"]
        ),
        CacheRule(
            id: "pnpm-cache", name: "pnpm metadata cache", category: .packageCaches,
            paths: ["Library/Caches/pnpm"], baseRisk: .safe,
            explanation: "Package metadata pnpm keeps to resolve versions faster.",
            regenerate: "Refetched automatically.", tool: "pnpm"
        ),
        CacheRule(
            id: "npm-cache", name: "npm cache", category: .packageCaches,
            paths: [".npm/_cacache"], baseRisk: .safe,
            explanation: "Tarballs npm has downloaded.",
            regenerate: "npm downloads packages again on the next install.",
            tool: "npm", lockfiles: ["package-lock.json"]
        ),
        CacheRule(
            id: "yarn-cache", name: "Yarn cache", category: .packageCaches,
            paths: ["Library/Caches/Yarn", ".yarn/berry/cache"], baseRisk: .safe,
            explanation: "Packages Yarn has downloaded.",
            regenerate: "Yarn downloads packages again on the next install.",
            tool: "yarn", lockfiles: ["yarn.lock"]
        ),
        CacheRule(
            id: "bun-cache", name: "Bun cache", category: .packageCaches,
            paths: [".bun/install/cache"], baseRisk: .safe,
            explanation: "Packages Bun has downloaded.",
            regenerate: "Bun downloads packages again on the next install.",
            tool: "bun", lockfiles: ["bun.lockb", "bun.lock"]
        ),
        CacheRule(
            id: "node-gyp", name: "node-gyp headers", category: .buildCaches,
            paths: ["Library/Caches/node-gyp", ".node-gyp"], baseRisk: .safe,
            explanation: "Node.js headers used to compile native modules.",
            regenerate: "Downloaded again when a native module is built."
        ),
        CacheRule(
            id: "puppeteer", name: "Puppeteer browsers", category: .buildCaches,
            paths: [".cache/puppeteer"], baseRisk: .safe,
            explanation: "Chrome builds downloaded by Puppeteer.",
            regenerate: "Puppeteer downloads a browser again when a project installs it."
        ),
        CacheRule(
            id: "playwright", name: "Playwright browsers", category: .buildCaches,
            paths: ["Library/Caches/ms-playwright"], baseRisk: .safe,
            explanation: "Browsers downloaded by Playwright.",
            regenerate: "Run `npx playwright install` again."
        ),
        CacheRule(
            id: "cypress", name: "Cypress binaries", category: .buildCaches,
            paths: ["Library/Caches/Cypress"], baseRisk: .safe,
            explanation: "Cypress test-runner app versions.",
            regenerate: "Downloaded again when a project installs Cypress."
        ),
        CacheRule(
            id: "electron", name: "Electron downloads", category: .buildCaches,
            paths: ["Library/Caches/electron", "Library/Caches/electron-builder"], baseRisk: .safe,
            explanation: "Electron runtimes downloaded while building apps.",
            regenerate: "Downloaded again on the next Electron install or build."
        ),

        // MARK: Python
        CacheRule(
            id: "pip-cache", name: "pip cache", category: .packageCaches,
            paths: ["Library/Caches/pip"], baseRisk: .safe,
            explanation: "Wheels and downloads pip keeps for reinstalls.",
            regenerate: "pip downloads packages again when needed."
        ),
        CacheRule(
            id: "uv-cache", name: "uv cache", category: .packageCaches,
            paths: [".cache/uv", "Library/Caches/uv"], baseRisk: .safe,
            explanation: "Packages uv has downloaded. Virtual environments link into it.",
            regenerate: "uv downloads packages again on the next sync.",
            tool: "uv", lockfiles: ["uv.lock"], blockingProcesses: ["uv"]
        ),
        CacheRule(
            id: "rattler", name: "pixi / rattler cache", category: .packageCaches,
            paths: ["Library/Caches/rattler"], baseRisk: .safe,
            explanation: "Conda packages downloaded by pixi.",
            regenerate: "pixi downloads packages again on the next install.",
            lockfiles: ["pixi.lock"]
        ),
        CacheRule(
            id: "poetry-cache", name: "Poetry cache", category: .packageCaches,
            paths: ["Library/Caches/pypoetry"], baseRisk: .safe,
            explanation: "Packages and virtualenvs Poetry keeps.",
            regenerate: "Run `poetry install` again in your projects.",
            tool: "poetry", lockfiles: ["poetry.lock"]
        ),

        // MARK: AI models
        CacheRule(
            id: "huggingface", name: "Hugging Face models", category: .mlModels,
            paths: [".cache/huggingface"], baseRisk: .review,
            explanation: "Models and datasets downloaded by transformers, diffusers and similar libraries.",
            regenerate: "Downloaded again the next time code loads a model (can be many GB)."
        ),
        CacheRule(
            id: "whisper", name: "Whisper models", category: .mlModels,
            paths: [".cache/whisper"], baseRisk: .review,
            explanation: "Speech-to-text model weights.",
            regenerate: "Downloaded again the next time Whisper runs."
        ),
        CacheRule(
            id: "torch-hub", name: "PyTorch Hub", category: .mlModels,
            paths: [".cache/torch"], baseRisk: .review,
            explanation: "Model weights downloaded through torch.hub.",
            regenerate: "Downloaded again when code requests the model."
        ),
        CacheRule(
            id: "ollama", name: "Ollama models", category: .mlModels,
            paths: [".ollama/models"], baseRisk: .review,
            explanation: "Local LLMs pulled with Ollama.",
            regenerate: "Run `ollama pull <model>` again.",
            tool: "ollama", blockingProcesses: ["ollama", "Ollama.app"]
        ),
        CacheRule(
            id: "lmstudio", name: "LM Studio models", category: .mlModels,
            paths: [".lmstudio/models", ".cache/lm-studio/models"], baseRisk: .review,
            explanation: "Local LLMs downloaded in LM Studio.",
            regenerate: "Download them again from LM Studio.",
            blockingProcesses: ["LM Studio.app"]
        ),

        // MARK: JVM, Rust, Go
        CacheRule(
            id: "gradle", name: "Gradle caches", category: .buildCaches,
            paths: [".gradle/caches", ".gradle/wrapper/dists"], baseRisk: .safe,
            explanation: "Dependencies and Gradle distributions.",
            regenerate: "Downloaded again on the next Gradle build.",
            lockfiles: ["build.gradle", "build.gradle.kts"], blockingProcesses: ["java"]
        ),
        CacheRule(
            id: "maven", name: "Maven repository", category: .packageCaches,
            paths: [".m2/repository"], baseRisk: .review,
            explanation: "Dependencies Maven has downloaded.",
            regenerate: "Downloaded again on the next build.",
            lockfiles: ["pom.xml"],
            note: "Artifacts you built yourself with `mvn install` live here too and are not re-downloadable."
        ),
        CacheRule(
            id: "cargo", name: "Cargo registry", category: .packageCaches,
            paths: [".cargo/registry/cache", ".cargo/registry/src", ".cargo/git/checkouts"], baseRisk: .safe,
            explanation: "Crates Cargo has downloaded and unpacked.",
            regenerate: "Downloaded again on the next cargo build.",
            tool: "cargo", lockfiles: ["Cargo.lock"], blockingProcesses: ["cargo", "rust-analyzer"]
        ),
        CacheRule(
            id: "go-mod", name: "Go module cache", category: .packageCaches,
            paths: ["go/pkg/mod"], baseRisk: .safe,
            explanation: "Go modules downloaded by the go tool.",
            regenerate: "Downloaded again on the next go build.",
            tool: "go", lockfiles: ["go.sum"], blockingProcesses: ["gopls"],
            commandArguments: ["clean", "-modcache"]
        ),
        CacheRule(
            id: "go-build", name: "Go build cache", category: .buildCaches,
            paths: ["Library/Caches/go-build"], baseRisk: .safe,
            explanation: "Compiled Go packages.",
            regenerate: "Rebuilt on the next go build.",
            tool: "go", commandArguments: ["clean", "-cache"]
        ),

        // MARK: Apple
        CacheRule(
            id: "xcode-deriveddata", name: "Xcode DerivedData", category: .buildCaches,
            paths: ["Library/Developer/Xcode/DerivedData"], baseRisk: .safe,
            explanation: "Build products and indexes for every project Xcode has opened.",
            regenerate: "Xcode rebuilds it on the next build.",
            blockingProcesses: ["Xcode.app"]
        ),
        CacheRule(
            id: "xcode-device-support", name: "iOS device support files", category: .buildCaches,
            paths: ["Library/Developer/Xcode/iOS DeviceSupport", "Library/Developer/Xcode/watchOS DeviceSupport"],
            baseRisk: .review,
            explanation: "Debug symbols copied from every device you have connected.",
            regenerate: "Copied again when you next connect a device (takes a few minutes).",
            blockingProcesses: ["Xcode.app"]
        ),
        CacheRule(
            id: "simulator-caches", name: "Simulator caches", category: .buildCaches,
            paths: ["Library/Developer/CoreSimulator/Caches"], baseRisk: .safe,
            explanation: "Dyld and runtime caches for simulators.",
            regenerate: "Rebuilt when a simulator boots.",
            blockingProcesses: ["Simulator.app", "Xcode.app"]
        ),
        CacheRule(
            id: "cocoapods", name: "CocoaPods cache", category: .packageCaches,
            paths: ["Library/Caches/CocoaPods"], baseRisk: .safe,
            explanation: "Pods CocoaPods has downloaded.",
            regenerate: "Downloaded again on the next `pod install`.",
            lockfiles: ["Podfile.lock"]
        ),
        CacheRule(
            id: "homebrew", name: "Homebrew downloads", category: .packageCaches,
            paths: ["Library/Caches/Homebrew"], baseRisk: .safe,
            explanation: "Bottles and source archives from past installs and upgrades. Runs `brew cleanup`, which also removes outdated versions of installed formulae.",
            regenerate: "Downloaded again if you reinstall a formula.",
            tool: "brew", blockingProcesses: ["brew"],
            commandArguments: ["cleanup", "-s", "--prune=all"]
        ),

        // MARK: Browsers and editors
        CacheRule(
            id: "chrome-cache", name: "Chrome cache", category: .appCaches,
            paths: ["Library/Caches/Google/Chrome"], baseRisk: .safe,
            explanation: "Web page cache. Logins, history and bookmarks are stored elsewhere.",
            regenerate: "Refilled as you browse.",
            blockingProcesses: ["Google Chrome.app"]
        ),
        CacheRule(
            id: "brave-cache", name: "Brave cache", category: .appCaches,
            paths: ["Library/Caches/BraveSoftware"], baseRisk: .safe,
            explanation: "Web page cache. Logins, history and bookmarks are stored elsewhere.",
            regenerate: "Refilled as you browse.",
            blockingProcesses: ["Brave Browser.app"]
        ),
        CacheRule(
            id: "firefox-cache", name: "Firefox cache", category: .appCaches,
            paths: ["Library/Caches/Firefox"], baseRisk: .safe,
            explanation: "Web page cache. Logins, history and bookmarks are stored elsewhere.",
            regenerate: "Refilled as you browse.",
            blockingProcesses: ["Firefox.app"]
        ),
        CacheRule(
            id: "vscode-cache", name: "VS Code caches", category: .appCaches,
            paths: [
                "Library/Application Support/Code/Cache",
                "Library/Application Support/Code/CachedData",
                "Library/Application Support/Code/CachedExtensionVSIXs",
                "Library/Application Support/Code/Service Worker/CacheStorage",
            ],
            baseRisk: .safe,
            explanation: "Compiled code and downloaded extension packages. Settings and extensions are untouched.",
            regenerate: "Rebuilt when VS Code starts.",
            blockingProcesses: ["Visual Studio Code.app"]
        ),
        CacheRule(
            id: "jetbrains-cache", name: "JetBrains caches", category: .appCaches,
            paths: ["Library/Caches/JetBrains"], baseRisk: .safe,
            explanation: "Indexes and caches for IntelliJ-based IDEs.",
            regenerate: "Re-indexed when you open a project.",
            blockingProcesses: ["IntelliJ IDEA.app", "WebStorm.app", "PyCharm.app", "Android Studio.app", "GoLand.app", "CLion.app", "RustRover.app"]
        ),
    ]

    /// Builds unsized items for every rule that has data on disk.
    public static func items(home: URL, snapshot: SystemSnapshot, projects: ProjectIndex) -> [CleanupItem] {
        let fm = FileManager.default
        return rules.compactMap { rule in
            let existing = rule.paths
                .map { home.appendingPathComponent($0) }
                .filter { fm.fileExists(atPath: $0.path) }
            guard !existing.isEmpty else { return nil }

            var checks: [Check] = []
            var orphaned = false
            var action = CleanupAction.removePaths

            if let tool = rule.tool {
                if let path = snapshot.which(tool) {
                    if let args = rule.commandArguments {
                        action = .command(CommandSpec(executable: path, arguments: args))
                        checks.append(Check(.info, "Cleaned with `\(([tool] + args).joined(separator: " "))` rather than deleting files"))
                    }
                } else {
                    orphaned = true
                    checks.append(Check(.pass, "\(tool) is not installed; this is leftover data"))
                }
            }

            if !rule.lockfiles.isEmpty {
                let users = projects.projects(using: rule.lockfiles)
                if users.isEmpty {
                    checks.append(Check(.pass, "None of your scanned projects use it"))
                } else {
                    let names = users.prefix(3).map(\.lastPathComponent).joined(separator: ", ")
                    let more = users.count > 3 ? " and \(users.count - 3) more" : ""
                    checks.append(Check(.info, "Used by \(names)\(more); they re-download on the next install"))
                }
            }

            if let note = rule.note { checks.append(Check(.warn, note)) }

            return CleanupItem(
                id: rule.id,
                name: rule.name,
                category: rule.category,
                paths: existing,
                action: action,
                explanation: rule.explanation,
                regenerate: rule.regenerate,
                baseRisk: rule.baseRisk,
                checks: checks,
                blockingProcesses: rule.blockingProcesses,
                orphaned: orphaned
            )
        }
    }
}
