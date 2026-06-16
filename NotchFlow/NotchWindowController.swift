import AppKit
import NotchFlowCore
import SwiftUI

@MainActor
final class NotchWindowController {
    private let model: NotchStatusModel
    private var panel: NSPanel?

    init(model: NotchStatusModel) {
        self.model = model
    }

    func show() {
        let panel = ensurePanel()
        resize(panel, animated: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    func hide() {
        guard let panel else {
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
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
        panel.contentView = NSHostingView(rootView: NotchStatusView(model: model))
        self.panel = panel
        return panel
    }

    private func resize(_ panel: NSPanel, animated: Bool) {
        let frame = targetFrame()
        guard animated else {
            panel.setFrame(frame, display: true)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(frame, display: true)
        }
    }

    private func targetFrame() -> NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let screenFrame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let height = targetHeight()
        let maxWidth = max(320, screenFrame.width - 40)
        let width = min(targetWidth(), maxWidth)
        let x = screenFrame.midX - width / 2
        let y = screenFrame.maxY - height - 5
        return NSRect(x: x, y: y, width: width, height: height)
    }

    private func targetWidth() -> CGFloat {
        if model.activeItems.count > 1 {
            return 840
        }
        switch model.status {
        case .idle: return 180
        case .running: return 800
        case .success: return 620
        case .failed, .waiting: return 720
        }
    }

    private func targetHeight() -> CGFloat {
        let visibleCount = min(max(model.activeItems.count, 1), 4)
        guard visibleCount > 1 else {
            return 74
        }
        let overflowHeight: CGFloat = model.overflowCount(limit: 4) > 0 ? 24 : 0
        return 30 + CGFloat(visibleCount * 43) + overflowHeight
    }
}
