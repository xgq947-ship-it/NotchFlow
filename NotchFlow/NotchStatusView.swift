import NotchFlowCore
import SwiftUI

struct NotchStatusView: View {
    @ObservedObject var model: NotchStatusModel
    /// 入场时是否播放"从刘海展开"动画（仅在隐藏→显示的首帧为 true；可见期间的内容更新为 false）。
    var animateEntrance: Bool = true
    private let visibleLimit = 4

    @State private var shown = false

    var body: some View {
        capsule
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 3)
            .padding(.top, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // 从刘海中心向下"长出来"：纵向为主、横向略收，锚点在顶部中心。
            .scaleEffect(x: shown ? 1 : 0.18, y: shown ? 1 : 0.42, anchor: .top)
            .opacity(shown ? 1 : 0)
            .onAppear {
                if animateEntrance {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
                        shown = true
                    }
                } else {
                    shown = true
                }
            }
    }

    private var capsule: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Color.black.opacity(0.88))
                .overlay(.ultraThinMaterial.opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    .white.opacity(0.28),
                                    .white.opacity(0.04),
                                    model.status.accentColor.opacity(0.22)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.8
                        )
                )
                .shadow(color: .black.opacity(0.5), radius: 16, y: 7)

            if model.status == .running {
                ShimmerView(color: model.status.accentColor.opacity(0.20))
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                    .allowsHitTesting(false)
            }

            VStack(spacing: rowSpacing) {
                ForEach(displayItems) { item in
                    WorkflowStatusRow(item: item, compact: displayItems.count > 1)
                }

                if overflowCount > 0 {
                    Text("+\(overflowCount) 个 workflow")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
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
}

private struct WorkflowStatusRow: View {
    var item: WorkflowDisplayItem
    var compact: Bool

    // 单条进行中：圆点脉动 + 流光已经表达"running"，再挂个 RUNNING 徽章是冗余 → 隐藏。
    // 成功/失败/等待 的徽章（DONE/FAILED/WAITING）是有信息量的，保留。
    private var showsBadge: Bool {
        if item.status == .running && !compact {
            return false
        }
        return true
    }

    var body: some View {
        VStack(spacing: compact ? 5 : 6) {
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
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 12)
                if showsBadge {
                    Text(item.status.label)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(item.status.accentColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(item.status.accentColor.opacity(0.12))
                        )
                }
            }
            // 进度条只在进行中/有明确进度时才占位，避免成功/失败态多一条冗余横线。
            if item.status == .running || item.progress != nil {
                ProgressBarView(progress: item.progress, status: item.status)
                    .frame(height: compact ? 3 : 4)
            }
        }
    }
}
