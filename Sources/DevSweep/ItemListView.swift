import DevSweepCore
import SwiftUI

struct ItemListView: View {
    @Environment(AppModel.self) private var model
    let category: ItemCategory

    var body: some View {
        let items = model.items(in: category)
        List {
            ForEach(items) { item in
                ItemRow(item: item)
            }
        }
        .listStyle(.inset)
        .navigationTitle(category.title)
        .toolbar {
            ToolbarItemGroup {
                Menu {
                    Button("Select all safe") { model.selectAll(risk: .safe, in: category) }
                    Button("Select all safe and review") {
                        model.selectAll(risk: .safe, in: category)
                        model.selectAll(risk: .review, in: category)
                    }
                    Divider()
                    Button("Deselect all") { model.deselectAll(in: category) }
                } label: {
                    Label("Select", systemImage: "checklist")
                }
            }
        }
        .overlay {
            if items.isEmpty {
                ContentUnavailableView("Nothing here", systemImage: "checkmark.seal", description: Text("No items in this category."))
            }
        }
    }
}

struct ItemRow: View {
    @Environment(AppModel.self) private var model
    let item: CleanupItem
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Toggle("", isOn: Binding(
                    get: { model.selection.contains(item.id) },
                    set: { _ in model.toggle(item) }
                ))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(item.isBlocked)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(item.name).font(.body.weight(.medium))
                        if case .command(let spec) = item.action {
                            Text(spec.display).font(.caption.monospaced()).foregroundStyle(.secondary)
                                .padding(.horizontal, 5).background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                        }
                    }
                    Text(item.displayPath).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    if let headline = item.checks.first, headline.status >= .warn {
                        Label(headline.message, systemImage: headline.status.symbol)
                            .font(.caption)
                            .foregroundStyle(headline.status.color)
                            .lineLimit(1)
                    }
                }
                Spacer()
                RiskBadge(item: item)
                SizeText(bytes: item.size.reclaimable).frame(minWidth: 80, alignment: .trailing)
                Button {
                    withAnimation(.snappy) { expanded.toggle() }
                } label: {
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Show checks")
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.snappy) { expanded.toggle() } }

            if expanded {
                ItemDetail(item: item)
                    .padding(.leading, 32)
                    .padding(.bottom, 10)
            }
        }
        .opacity(item.isBlocked ? 0.7 : 1)
    }
}

struct ItemDetail: View {
    @Environment(AppModel.self) private var model
    let item: CleanupItem

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow {
                    Text("What it is").foregroundStyle(.secondary)
                    Text(item.explanation)
                }
                GridRow {
                    Text("If removed").foregroundStyle(.secondary)
                    Text(item.regenerate)
                }
                GridRow {
                    Text("Size").foregroundStyle(.secondary)
                    Text(sizeLine)
                }
            }
            .font(.callout)

            VStack(alignment: .leading, spacing: 4) {
                Text("Checks").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(Array(item.checks.enumerated()), id: \.offset) { _, check in
                    CheckRow(check: check)
                }
            }

            HStack {
                ForEach(item.paths, id: \.self) { path in
                    Button {
                        model.reveal(path)
                    } label: {
                        Label(item.paths.count > 1 ? path.lastPathComponent : "Show in Finder", systemImage: "folder")
                    }
                    .controlSize(.small)
                }
            }
        }
        .padding(12)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
    }

    private var sizeLine: String {
        var s = "\(ByteFormat.string(item.size.allocated)) on disk"
        if item.size.reclaimable != item.size.allocated {
            s += ", frees \(ByteFormat.string(item.size.reclaimable))"
        }
        if item.size.fileCount > 0 { s += " · \(item.size.fileCount.formatted()) files" }
        if let d = item.size.newestModification { s += " · last written \(Age.describe(d))" }
        return s
    }
}
