import AppKit
import SwiftUI

@main
struct DevSweepApp: App {
    @State private var model = AppModel()

    init() {
        // Needed when launched as a bare executable (swift run) rather than an .app bundle.
        NSApplication.shared.setActivationPolicy(.regular)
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
