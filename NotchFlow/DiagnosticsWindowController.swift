import AppKit
import NotchFlowCore
import SwiftUI

@MainActor
final class DiagnosticsWindowController {
    private let snapshotProvider: () -> DiagnosticsSnapshot
    private var window: NSWindow?

    init(snapshotProvider: @escaping () -> DiagnosticsSnapshot) {
        self.snapshotProvider = snapshotProvider
    }

    func show() {
        let snapshot = snapshotProvider()
        let window = ensureWindow(snapshot: snapshot)
        window.contentView = NSHostingView(rootView: DiagnosticsView(snapshot: snapshot))
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.center()
    }

    private func ensureWindow(snapshot: DiagnosticsSnapshot) -> NSWindow {
        if let window {
            return window
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 360),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "NotchFlow · 关于"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: DiagnosticsView(snapshot: snapshot))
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
