import AppKit
import SwiftUI

/// Owns the standalone automation list window. Kept separate from the notch
/// status panel so the inventory never lands in the top status panel.
@MainActor
final class AutomationListWindowController {
    private var window: NSWindow?

    func show() {
        let window = ensureWindow()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.center()
    }

    private func ensureWindow() -> NSWindow {
        if let window {
            return window
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 580),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "NotchFlow · 自动化列表"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: AutomationListView())
        window.delegate = windowDelegate
        self.window = window
        return window
    }

    private lazy var windowDelegate = WindowDelegate()

    /// Restores `.accessory` activation once the window closes so the app stays
    /// a menu-bar-only utility (matching the existing notch behavior).
    private final class WindowDelegate: NSObject, NSWindowDelegate {
        func windowWillClose(_ notification: Notification) {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
