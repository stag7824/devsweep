import DevSweepCore
import SwiftUI

extension RiskLevel {
    var color: Color {
        switch self {
        case .safe: return .green
        case .review: return .orange
        case .caution: return .red
        }
    }
}

extension Check.Status {
    var symbol: String {
        switch self {
        case .pass: return "checkmark.circle.fill"
        case .info: return "info.circle"
        case .warn: return "exclamationmark.triangle.fill"
        case .block: return "xmark.octagon.fill"
        }
    }

    var color: Color {
        switch self {
        case .pass: return .green
        case .info: return .secondary
        case .warn: return .orange
        case .block: return .red
        }
    }
}

struct RiskBadge: View {
    let item: CleanupItem

    var body: some View {
        let (text, color): (String, Color) = item.isBlocked ? ("Blocked", .gray) : (item.risk.label, item.risk.color)
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(color)
            .background(color.opacity(0.15), in: Capsule())
    }
}

struct CheckRow: View {
    let check: Check

    var body: some View {
        Label {
            Text(check.message).textSelection(.enabled)
        } icon: {
            Image(systemName: check.status.symbol).foregroundStyle(check.status.color)
        }
        .font(.callout)
    }
}

struct SizeText: View {
    let bytes: Int64

    var body: some View {
        Text(ByteFormat.string(bytes))
            .monospacedDigit()
            .font(.body.weight(.medium))
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let caption: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Text(value).font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(color)
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Cleanable size of a group, or a dash when everything in it is blocked.
func cleanableLabel(_ items: [CleanupItem]) -> String {
    let bytes = items.filter { !$0.isBlocked }.reduce(Int64(0)) { $0 + $1.size.reclaimable }
    return bytes == 0 ? "—" : ByteFormat.string(bytes)
}
