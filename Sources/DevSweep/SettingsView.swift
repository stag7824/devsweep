import AppKit
import DevSweepCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var selectedRoot: URL?

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                List(selection: $selectedRoot) {
                    ForEach(model.roots, id: \.self) { root in
                        Label(root.path, systemImage: "folder").tag(root)
                    }
                }
                .frame(minHeight: 110)
                .listStyle(.bordered)

                HStack {
                    Button("Add…") { addRoot() }
                    Button("Remove") {
                        model.roots.removeAll { $0 == selectedRoot }
                        selectedRoot = nil
                    }
                    .disabled(selectedRoot == nil)
                    Spacer()
                    Button("Use suggested") { model.roots = SweepScanner.suggestedRoots() }
                }
            } header: {
                Text("Project folders")
            } footer: {
                Text("DevSweep looks for node_modules, build output and virtualenvs inside these folders. Caches in your Library are always checked.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Validation") {
                Stepper(value: $model.staleDays, in: 1...365) {
                    Text("Treat projects as idle after \(model.staleDays) days")
                }
            }

            Section("Cleaning") {
                Picker("Default action", selection: $model.mode) {
                    ForEach(CleanMode.allCases) { Text($0.title).tag($0) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 440)
    }

    private func addRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        if panel.runModal() == .OK {
            for url in panel.urls where !model.roots.contains(url) { model.roots.append(url) }
        }
    }
}
