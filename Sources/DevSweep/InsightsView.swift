import DevSweepCore
import SwiftUI

struct InsightsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                let insights = (model.result?.insights ?? []).sorted { $0.severity > $1.severity }
                if insights.isEmpty {
                    ContentUnavailableView("No insights", systemImage: "lightbulb", description: Text("Nothing unusual found."))
                }
                ForEach(insights) { InsightCard(insight: $0) }
            }
            .padding(24)
        }
        .navigationTitle("Insights")
    }
}

struct InsightCard: View {
    @Environment(AppModel.self) private var model
    let insight: Insight

    private var symbol: String {
        switch insight.kind {
        case .spotlight: return "magnifyingglass"
        case .icloud: return "icloud"
        case .disk: return "internaldrive"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(insight.severity.color == .secondary ? Color.accentColor : insight.severity.color)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 6) {
                Text(insight.title).font(.headline)
                Text(insight.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if let path = insight.path {
                        Button("Show in Finder") { model.reveal(path) }
                    }
                    if insight.kind == .spotlight {
                        Button("Open Spotlight Settings") { model.openSpotlightSettings() }
                    }
                }
                .controlSize(.small)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }
}
