import DevSweepCore
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let disk = model.result?.disk {
                    DiskBar(disk: disk)
                }

                HStack(spacing: 12) {
                    StatCard(
                        title: "Safe to clean",
                        value: ByteFormat.string(model.total { !$0.isBlocked && $0.risk == .safe }),
                        caption: "Regenerates automatically",
                        color: .green
                    )
                    StatCard(
                        title: "Worth a look",
                        value: ByteFormat.string(model.total { !$0.isBlocked && $0.risk > .safe }),
                        caption: "Re-download or reinstall needed",
                        color: .orange
                    )
                    StatCard(
                        title: "Blocked",
                        value: ByteFormat.string(model.total { $0.isBlocked }),
                        caption: "In use or protected right now",
                        color: .secondary
                    )
                }

                HStack {
                    Button {
                        model.selectAll(risk: .safe)
                    } label: {
                        Label("Select everything safe", systemImage: "checkmark.circle")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.total { !$0.isBlocked && $0.risk == .safe } == 0)

                    Spacer()
                    if let r = model.result {
                        Text("Scanned \(r.date.formatted(date: .omitted, time: .shortened)) in \(String(format: "%.1f", r.duration))s")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                Text("By category").font(.headline).padding(.top, 4)
                VStack(spacing: 0) {
                    ForEach(ItemCategory.allCases) { category in
                        let items = model.items(in: category)
                        if !items.isEmpty {
                            CategorySummaryRow(category: category, items: items)
                            Divider()
                        }
                    }
                }
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))

                let warnings = model.result?.insights.filter { $0.severity >= .warn } ?? []
                if !warnings.isEmpty {
                    Text("Insights").font(.headline).padding(.top, 4)
                    ForEach(warnings) { InsightCard(insight: $0) }
                }
            }
            .padding(24)
        }
        .navigationTitle("Overview")
    }
}

struct DiskBar: View {
    let disk: DiskSpace

    var body: some View {
        let used = Double(disk.total - disk.free) / Double(max(disk.total, 1))
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(ByteFormat.string(disk.free)).font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                Text("free of \(ByteFormat.string(disk.total))").foregroundStyle(.secondary)
            }
            ProgressView(value: used)
                .tint(used > 0.9 ? .red : used > 0.8 ? .orange : .accentColor)
        }
    }
}

struct CategorySummaryRow: View {
    @Environment(AppModel.self) private var model
    let category: ItemCategory
    let items: [CleanupItem]

    var body: some View {
        Button {
            model.sidebar = .category(category)
        } label: {
            HStack {
                Image(systemName: category.symbol).frame(width: 24).foregroundStyle(.tint)
                VStack(alignment: .leading) {
                    Text(category.title)
                    let blocked = items.filter(\.isBlocked).count
                    Text("\(items.count) item\(items.count == 1 ? "" : "s")" + (blocked > 0 ? " · \(blocked) blocked" : ""))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(cleanableLabel(items)).monospacedDigit().font(.body.weight(.medium))
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
