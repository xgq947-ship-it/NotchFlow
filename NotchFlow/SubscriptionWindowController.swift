import AppKit
import SwiftUI

@MainActor
final class SubscriptionWindowController {
    private let databaseURL: URL
    private var window: NSWindow?

    init(databaseURL: URL) {
        self.databaseURL = databaseURL
    }

    func show() {
        let window = ensureWindow()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if !window.setFrameUsingName("NotchFlowSubscriptionWindow") {
            window.center()
        }
        window.makeKeyAndOrderFront(nil)
    }

    private func ensureWindow() -> NSWindow {
        if let window {
            return window
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 940, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "NotchFlow · 订阅记录"
        window.minSize = NSSize(width: 780, height: 560)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.setFrameAutosaveName("NotchFlowSubscriptionWindow")
        window.contentView = NSHostingView(rootView: SubscriptionListView(databaseURL: databaseURL))
        window.delegate = windowDelegate
        self.window = window
        return window
    }

    private lazy var windowDelegate = WindowDelegate()

    private final class WindowDelegate: NSObject, NSWindowDelegate {
        func windowWillClose(_ notification: Notification) {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
