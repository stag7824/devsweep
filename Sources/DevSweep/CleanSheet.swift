import DevSweepCore
import SwiftUI

struct CleanSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            switch model.cleaning {
            case .idle, .confirming:
                ConfirmView()
            case .running(let done, let total, let current):
                VStack(spacing: 14) {
                    ProgressView(value: Double(done), total: Double(max(total, 1)))
                    Text(current.isEmpty ? "Starting…" : current).foregroundStyle(.secondary).lineLimit(1)
                }
                .padding(30)
                .frame(width: 440)
            case .finished(let report):
                ReportView(report: report)
            }
        }
        .interactiveDismissDisabled({ if case .running = model.cleaning { return true } else { return false } }())
    }
}

private struct ConfirmView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let items = model.selectedItems
        let reviewCount = items.filter { $0.risk > .safe }.count

        VStack(alignment: .leading, spacing: 16) {
            Text("Clean \(items.count) item\(items.count == 1 ? "" : "s")?").font(.title2.weight(.semibold))

            List(items) { item in
                HStack {
                    Text(item.name)
                    Spacer()
                    RiskBadge(item: item)
                    SizeText(bytes: item.size.reclaimable).frame(minWidth: 80, alignment: .trailing)
                }
            }
            .frame(minHeight: 140, maxHeight: 260)
            .listStyle(.bordered)

            if reviewCount > 0 {
                Label("\(reviewCount) item\(reviewCount == 1 ? " needs" : "s need") a re-download or reinstall afterwards.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }

            Picker("Mode", selection: $model.mode) {
                ForEach(CleanMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text(model.mode == .trash
                 ? "Items go to the Trash, so you can put them back. Space is freed when you empty the Trash."
                 : "Space is freed right away. This cannot be undone.")
                .font(.callout)
                .foregroundStyle(.secondary)

            Text("Every item is checked again right before it is removed. Anything that has become busy is skipped.")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Text("Total: ").foregroundStyle(.secondary) + Text(ByteFormat.string(model.selectedBytes)).bold()
                Spacer()
                Button("Cancel", role: .cancel) { model.cleaning = .idle }
                    .keyboardShortcut(.cancelAction)
                Button(model.mode == .trash ? "Move to Trash" : "Delete") { model.clean() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(model.mode == .permanent ? .red : .accentColor)
            }
        }
        .padding(24)
        .frame(width: 520)
    }
}

private struct ReportView: View {
    @Environment(AppModel.self) private var model
    let report: CleanReport

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: report.count(.failed) == 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(report.count(.failed) == 0 ? .green : .orange)
                    .font(.title)
                VStack(alignment: .leading) {
                    Text(headline).font(.title2.weight(.semibold))
                    Text(subline).foregroundStyle(.secondary)
                }
            }

            List(report.outcomes) { o in
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: o.status == .cleaned ? "checkmark.circle.fill" : o.status == .skipped ? "minus.circle" : "xmark.circle.fill")
                        .foregroundStyle(o.status == .cleaned ? .green : o.status == .skipped ? .secondary : .red)
                    VStack(alignment: .leading) {
                        Text(o.name)
                        Text(o.message).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if o.status == .cleaned { SizeText(bytes: o.expectedBytes) }
                }
            }
            .frame(minHeight: 140, maxHeight: 280)
            .listStyle(.bordered)

            HStack {
                if let log = report.logFile {
                    Button("Show log") { model.reveal(log) }
                }
                if report.mode == .trash, report.count(.cleaned) > 0 {
                    Button("Open Trash") { model.openTrash() }
                }
                Spacer()
                Button("Done") { model.cleaning = .idle }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private var headline: String {
        let n = report.count(.cleaned)
        if report.mode == .permanent {
            return "Freed \(ByteFormat.string(report.freedBytes))"
        }
        return "Moved \(n) item\(n == 1 ? "" : "s") to the Trash"
    }

    private var subline: String {
        var parts: [String] = []
        if let a = report.diskAfter { parts.append("\(ByteFormat.string(a.free)) free now") }
        if report.mode == .trash { parts.append("empty the Trash to free \(ByteFormat.string(report.expectedBytes))") }
        let skipped = report.count(.skipped), failed = report.count(.failed)
        if skipped > 0 { parts.append("\(skipped) skipped") }
        if failed > 0 { parts.append("\(failed) failed") }
        return parts.joined(separator: " · ")
    }
}
