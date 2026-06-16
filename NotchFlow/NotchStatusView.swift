import NotchFlowCore
import SwiftUI

struct NotchStatusView: View {
    @ObservedObject var model: NotchStatusModel
    private let visibleLimit = 4

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black)
                .frame(width: 178, height: 32)
                .offset(y: -16)
                .shadow(color: .black.opacity(0.32), radius: 8, y: 4)

            capsule
                .frame(height: capsuleHeight)
                .padding(.horizontal, 3)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var capsule: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 33, style: .continuous)
                .fill(Color.black.opacity(0.86))
                .overlay(.ultraThinMaterial.opacity(0.18))
                .clipShape(RoundedRectangle(cornerRadius: 33, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 33, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [.white.opacity(0.30), .white.opacity(0.04), model.status.accentColor.opacity(0.20)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.8
                        )
                )
                .shadow(color: .black.opacity(0.55), radius: 18, y: 8)

            if model.status == .running {
                ShimmerView(color: model.status.accentColor.opacity(0.22))
                    .clipShape(RoundedRectangle(cornerRadius: 33, style: .continuous))
                    .allowsHitTesting(false)
            }

            VStack(spacing: rowSpacing) {
                ForEach(displayItems) { item in
                    WorkflowStatusRow(item: item, compact: displayItems.count > 1)
                }

                if overflowCount > 0 {
                    Text("+\(overflowCount) 个 workflow")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.52))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
        }
    }

    private var displayItems: [WorkflowDisplayItem] {
        let items = model.visibleItems(limit: visibleLimit)
        return items.isEmpty ? [.idle] : items
    }

    private var overflowCount: Int {
        model.overflowCount(limit: visibleLimit)
    }

    private var rowSpacing: CGFloat {
        displayItems.count > 1 ? 8 : 7
    }

    private var capsuleHeight: CGFloat {
        guard displayItems.count > 1 else {
            return 66
        }
        let overflowHeight: CGFloat = overflowCount > 0 ? 20 : 0
        return 24 + CGFloat(displayItems.count * 39) + CGFloat(displayItems.count - 1) * rowSpacing + overflowHeight
    }
}

private struct WorkflowStatusRow: View {
    var item: WorkflowDisplayItem
    var compact: Bool

    var body: some View {
        VStack(spacing: compact ? 5 : 7) {
            HStack(spacing: 12) {
                StatusDotView(status: item.status)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.taskName)
                        .font(.system(size: compact ? 12.5 : 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Text(item.message)
                        .font(.system(size: compact ? 10.5 : 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.64))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 12)
                Text(item.status.label)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(item.status.accentColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(item.status.accentColor.opacity(0.12))
                    )
            }
            ProgressBarView(progress: item.progress, status: item.status)
                .frame(height: compact ? 3 : 4)
        }
    }
}
