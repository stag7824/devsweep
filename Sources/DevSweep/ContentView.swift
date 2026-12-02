import DevSweepCore
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 210, ideal: 230)
        } detail: {
            Group {
                if model.result == nil {
                    WelcomeView()
                } else {
                    switch model.sidebar {
                    case .overview: OverviewView()
                    case .category(let c): ItemListView(category: c)
                    case .insights: InsightsView()
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !model.selection.isEmpty { SelectionBar() }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if model.isScanning {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(model.status).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                } else {
                    Button { model.scan() } label: { Label("Scan", systemImage: "arrow.clockwise") }
                        .help("Scan again (⌘R)")
                }
            }
        }
        .sheet(isPresented: $model.isCleaningSheetShown) {
            CleanSheet()
        }
        .task {
            let args = CommandLine.arguments
            if let dir = Snapshotter.directory, model.result == nil {
                try? await Task.sleep(for: .seconds(1))
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                Snapshotter.save(dir.appendingPathComponent("welcome.png"))
            }
            if args.contains("--scan") || args.contains("--snapshot"), model.result == nil { model.scan() }
        }
        .onChange(of: model.isScanning) { _, scanning in
            if !scanning, model.result != nil { Snapshotter.run(model: model) }
        }
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.sidebar) {
            Label("Overview", systemImage: "gauge.with.dots.needle.50percent")
                .tag(SidebarSection.overview)

            if model.result != nil {
                Section("Categories") {
                    ForEach(ItemCategory.allCases) { category in
                        let items = model.items(in: category)
                        if !items.isEmpty {
                            HStack {
                                Label(category.title, systemImage: category.symbol)
                                Spacer()
                                Text(cleanableLabel(items))
                                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                            }
                            .tag(SidebarSection.category(category))
                        }
                    }
                }
                Section("Analysis") {
                    HStack {
                        Label("Insights", systemImage: "lightbulb")
                        Spacer()
                        let warnings = model.result?.insights.filter { $0.severity >= .warn }.count ?? 0
                        if warnings > 0 {
                            Text("\(warnings)").font(.caption.weight(.semibold)).padding(.horizontal, 6)
                                .background(.orange.opacity(0.2), in: Capsule())
                        }
                    }
                    .tag(SidebarSection.insights)
                }
            }
        }
    }
}

struct WelcomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: AppIcon.image)
                .resizable()
                .interpolation(.high)
                .frame(width: 128, height: 128)
                .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
            Text("Find the space your dev tools are using").font(.title2.weight(.semibold))
            Text("DevSweep looks at package caches, AI models, build output, old toolchains and project folders, checks each one, and only cleans what you pick.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 460)
            VStack(alignment: .leading, spacing: 4) {
                Text("Project folders").font(.caption).foregroundStyle(.secondary)
                if model.roots.isEmpty {
                    Text("None yet — add one in Settings (⌘,)").font(.callout)
                }
                ForEach(model.roots, id: \.self) { Text($0.path).font(.callout.monospaced()) }
            }
            .padding(12)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))

            if model.isScanning {
                ProgressView(model.status).frame(maxWidth: 320)
            } else {
                Button { model.scan() } label: {
                    Text("Scan").frame(minWidth: 120)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SelectionBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack {
            Text("\(model.selection.count) selected")
            Text("·").foregroundStyle(.secondary)
            SizeText(bytes: model.selectedBytes)
            Spacer()
            Button("Deselect all") { model.deselectAll() }
            Button { model.confirmClean() } label: {
                Text("Clean…").frame(minWidth: 70)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}
