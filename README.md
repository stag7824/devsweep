<p align="center"><img src="Resources/AppIcon.png" width="128" alt="DevSweep icon"></p>

# DevSweep

A native macOS app that finds the disk space developer tools quietly use (package caches, AI models, build output, old Node versions, `node_modules` in forgotten projects), checks every item before anything is touched, and cleans only what you pick.

![Overview](docs/overview.png)

## Why another cleaner

Most cleaners show a big number and a button. DevSweep shows the evidence behind every item: what it is, how it comes back, and the checks that decided whether it's safe. Anything in use or protected is blocked, and every item is checked again right before it's removed.

| | |
|---|---|
| ![Package caches](docs/packageCaches.png) | ![Insights](docs/insights.png) |

## What it finds

| Category | Examples |
|---|---|
| Package caches | pnpm store, npm, Yarn, Bun, pip, uv, pixi, Poetry, Maven, Cargo, Go modules, CocoaPods, Homebrew |
| Build & IDE caches | Xcode DerivedData, device support, simulator caches, Gradle, Go build cache, node-gyp, Puppeteer, Playwright, Cypress, Electron |
| AI models | Hugging Face, Whisper, PyTorch Hub, Ollama, LM Studio |
| Containers | Docker images and build cache (via `docker system prune`) |
| Toolchain versions | Node versions installed with nvm or fnm |
| Project artifacts | `node_modules`, `.next`, `.nuxt`, `.svelte-kit`, `.turbo`, Rust `target`, Python virtualenvs, Gradle `build`, `Pods`, `.dart_tool` |
| Browser & app caches | Chrome, Brave, Firefox, VS Code, JetBrains |

It also reports **insights** that aren't deletions:
- Dependency folders that clutter Spotlight search, with a shortcut to Search Privacy.
- Project folders inside an iCloud-synced Desktop or Documents, and what `.nosync` does.
- Free disk space.

## How it decides

Each item gets a rating: **Safe** (regenerates automatically), **Review** (needs a big re-download or a reinstall), **Caution** (may not be recreatable), or **Blocked**.

Checks include:

- **Safety guard.** Never touches symlinks, anything outside your home folder, top-level or system folders, keychains, iCloud Drive, `~/.ssh`, or any folder containing a git repository.
- **In use.** Uses `lsof` and the process list to block items with open files, or whose app is running (Xcode, browsers, Ollama…).
- **Ownership.** Data whose tool is no longer installed is marked as leftover.
- **Who uses it.** Lockfiles in your projects show which caches they rely on.
- **Git.** Project artifacts must be git-ignored; folders with committed files are blocked.
- **Activity.** Projects changed recently are flagged, because you'd need to reinstall before running them.
- **Rebuildability.** Python virtualenvs without a requirements file are rated Caution.
- **Node versions.** Your default and active versions are blocked. Global packages and `.nvmrc` pins are flagged.
- **Hard links.** Sizes count what deleting would actually free. A pnpm store that hard-links into projects frees less than its apparent size.
- **Right tool for the job.** Homebrew, Go and Docker are cleaned with their own commands (`brew cleanup`, `go clean`, `docker system prune`) instead of by deleting files.

When you clean, DevSweep:
1. Checks every selected item again (running apps, open files, safety guard).
2. Moves it to the Trash (default) or deletes it permanently.
3. Confirms it's gone and measures the change in free space.
4. Writes a JSON log to `~/Library/Logs/DevSweep/`.

## Install

Requires macOS 14 or later and Xcode 16 or later (or the Swift toolchain).

```sh
git clone <this repo> devsweep && cd devsweep
scripts/build-app.sh --install     # builds and copies DevSweep.app to ~/Applications
```

Or run it from source with `swift run DevSweep`.

The app isn't sandboxed: it needs to read caches across your home folder. It doesn't need Full Disk Access.

## Command line

The same engine is available as `devsweep-cli` (also bundled inside the app at `DevSweep.app/Contents/MacOS/devsweep-cli`):

```sh
swift run devsweep-cli scan                       # every item with its checks
swift run devsweep-cli scan --json                # machine-readable
swift run devsweep-cli scan --root ~/Projects     # choose project folders
swift run devsweep-cli clean --safe               # dry run of everything rated Safe
swift run devsweep-cli clean --id npm-cache --yes # clean one item (to the Trash)
swift run devsweep-cli clean --safe --permanent --yes
```

## Development

```sh
swift build
swift test
swift run DevSweep --scan              # scan on launch
swift run DevSweep --snapshot ./shots  # save a PNG of every screen, then quit
```

The app icon is drawn in code: `swift scripts/make-icon.swift Resources/AppIcon.icns` regenerates it.

`Sources/DevSweepCore` holds all scanning, validation and cleaning logic and is covered by tests. `Sources/DevSweep` is the SwiftUI app and `Sources/DevSweepCLI` is the command line tool.

Adding a cache is usually one entry in [`CacheCatalog.swift`](Sources/DevSweepCore/CacheCatalog.swift), and a new project artifact is one entry in [`ProjectScanner.swift`](Sources/DevSweepCore/ProjectScanner.swift). Pull requests are welcome.

## License

MIT
