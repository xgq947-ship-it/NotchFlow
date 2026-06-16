import AppKit
import NotchFlowCore
import SwiftUI

@MainActor
final class NotchWindowController {
    private let model: NotchStatusModel
    private var panel: NSPanel?
    private var isVisible = false

    init(model: NotchStatusModel) {
        self.model = model
    }

    func show() {
        let panel = ensurePanel()
        let entering = !isVisible
        let frame = targetFrame()

        if entering {
            // 隐藏→显示：重建内容触发 SwiftUI 的"从刘海展开"入场动画；窗口直接就位。
            panel.contentView = NSHostingView(rootView: NotchStatusView(model: model, animateEntrance: true))
            panel.setFrame(frame, display: true)
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        } else {
            // 已可见、仅内容/尺寸变化：平滑改变窗口尺寸，不重放入场。
            panel.orderFrontRegardless()
            panel.alphaValue = 1
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(frame, display: true)
            }
        }
        isVisible = true
    }

    func hide() {
        guard let panel, isVisible else {
            return
        }
        isVisible = false
        // 向中心收拢 + 淡出 = 收回刘海。
        var collapsed = panel.frame
        let centerX = collapsed.midX
        collapsed.size.width = 56
        collapsed.origin.x = centerX - 28
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(collapsed, display: true)
            panel.animator().alphaValue = 0
        } completionHandler: {
            panel.orderOut(nil)
        }
    }

    private func ensurePanel() -> NSPanel {
        if let panel {
            return panel
        }
        let panel = NSPanel(
            contentRect: targetFrame(),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isMovableByWindowBackground = false
        // 透明区域不拦截点击：状态条不可交互，避免挡住下方窗口。
        panel.ignoresMouseEvents = true
        panel.contentView = NSHostingView(rootView: NotchStatusView(model: model, animateEntrance: true))
        self.panel = panel
        return panel
    }

    // MARK: - 布局

    private func targetFrame() -> NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let screenFrame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let topInset = screen?.safeAreaInsets.top ?? 0
        let hasNotch = topInset > 0

        let width = contentWidth()
        let height = contentHeight()
        let x = screenFrame.midX - width / 2
        // 有真刘海：贴在刘海下沿；无刘海：贴顶留一点缝。
        let topGap: CGFloat = hasNotch ? max(0, topInset - 2) : 6
        let y = screenFrame.maxY - height - topGap
        return NSRect(x: x, y: y, width: width, height: height)
    }

    /// 按当前内容自适应宽度（实测文本宽度），而不是写死固定值——这是旧版"像横幅"的根因修复。
    private func contentWidth() -> CGFloat {
        let items = model.visibleItems(limit: 4)
        let rows = items.isEmpty ? [WorkflowDisplayItem.idle] : items
        let multi = rows.count > 1

        let nameFont = Self.roundedFont(multi ? 12.5 : 14, .semibold)
        let messageFont = Self.roundedFont(multi ? 10.5 : 11.5, .medium)
        let badgeFont = Self.roundedFont(10, .bold)

        var widest: CGFloat = 0
        for item in rows {
            let nameWidth = min(Self.textWidth(item.taskName, nameFont), 360)
            let messageWidth = min(Self.textWidth(item.message, messageFont), 360)
            let textBlock = max(nameWidth, messageWidth)
            // 单条进行中不显示徽章（与视图一致）。
            let showsBadge = !(item.status == .running && !multi)
            let badgeWidth = showsBadge ? Self.textWidth(item.status.label, badgeFont) + 22 : 0
            // 圆点(10) + 间距(12) + 文本块 + Spacer(12) + 徽章
            let row = 10 + 12 + textBlock + 12 + badgeWidth
            widest = max(widest, row)
        }
        // 胶囊内边距 16*2 + 外层 3*2
        let total = widest + 32 + 6
        return min(max(total, 280), 660)
    }

    /// 窗口高度按行数给足（多出的透明区域不可见、不拦点击），避免裁切。
    private func contentHeight() -> CGFloat {
        let count = min(max(model.activeItems.count, 1), 4)
        guard count > 1 else {
            return 76
        }
        let overflow: CGFloat = model.overflowCount(limit: 4) > 0 ? 22 : 0
        return 28 + CGFloat(count) * 40 + CGFloat(count - 1) * 8 + overflow
    }

    // MARK: - 文本测量

    private static func roundedFont(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        if let descriptor = base.fontDescriptor.withDesign(.rounded) {
            return NSFont(descriptor: descriptor, size: size) ?? base
        }
        return base
    }

    private static func textWidth(_ text: String, _ font: NSFont) -> CGFloat {
        let size = (text as NSString).size(withAttributes: [.font: font])
        return ceil(size.width)
    }
}
