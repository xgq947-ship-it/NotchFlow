import AppKit
import NotchFlowCore
import SwiftUI

/// Owns the menu bar icon directly via an AppKit `NSStatusItem`, installed from
/// `AppDelegate.applicationDidFinishLaunching`, rather than SwiftUI's
/// `MenuBarExtra`. A `MenuBarExtra` is the SwiftUI-idiomatic way to do this, but
/// an explicit `NSStatusItem` keeps full control over the icon and its popover
/// and does not depend on SwiftUI scene wiring.
@MainActor
final class StatusItemController {
    private let model: NotchStatusModel
    private let launchAtLoginController: LaunchAtLoginController
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?

    init(model: NotchStatusModel, launchAtLoginController: LaunchAtLoginController) {
        self.model = model
        self.launchAtLoginController = launchAtLoginController
    }

    func install() {
        guard statusItem == nil else {
            return
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "capsule.tophalf.filled", accessibilityDescription: "NotchFlow")
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
        statusItem = item

        let hostingController = NSHostingController(
            rootView: MenuBarContent(model: model, launchAtLoginController: launchAtLoginController)
        )
        hostingController.sizingOptions = [.preferredContentSize]

        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = hostingController
        self.popover = popover
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem?.button, let popover else {
            return
        }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
