import AppKit
import SwiftUI

@main
struct DevSweepApp: App {
    @State private var model = AppModel()

    init() {
        // Needed when launched as a bare executable (swift run) rather than an .app bundle.
        NSApplication.shared.setActivationPolicy(.regular)
        // Inside DevSweep.app the bundle provides the icon; under `swift run` use the repo copy.
        NSApplication.shared.applicationIconImage = AppIcon.image
        DispatchQueue.main.async { NSApplication.shared.activate(ignoringOtherApps: true) }
    }

    var body: some Scene {
        WindowGroup("DevSweep") {
            ContentView()
                .environment(model)
                .frame(minWidth: 920, minHeight: 600)
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About DevSweep") {
                    NSApplication.shared.orderFrontStandardAboutPanel(options: [
                        .applicationIcon: AppIcon.image,
                        .applicationName: "DevSweep",
                        .credits: NSAttributedString(
                            string: "Finds and safely cleans developer disk usage.\nOpen source under the MIT license.",
                            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]
                        ),
                    ])
                }
            }
            CommandGroup(after: .newItem) {
                Button("Scan") { model.scan() }
                    .keyboardShortcut("r")
                    .disabled(model.isScanning)
            }
        }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

enum AppIcon {
    static let image: NSImage = {
        if Bundle.main.bundleURL.pathExtension == "app",
           let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: url) {
            return icon
        }
        let dev = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/AppIcon.png")
        return NSImage(contentsOf: dev) ?? NSApplication.shared.applicationIconImage
    }()
}
