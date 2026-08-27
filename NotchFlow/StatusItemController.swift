import AppKit
import NotchFlowCore

/// Owns the menu-bar entry with a stable AppKit identity. The explicit
/// `autosaveName` prevents this item from sharing SwiftUI's generic `Item-0`
/// visibility record, which can leave the item permanently hidden.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let model: NotchStatusModel
    private let launchAtLoginController: LaunchAtLoginController
    private var statusItem: NSStatusItem?

    init(model: NotchStatusModel, launchAtLoginController: LaunchAtLoginController) {
        self.model = model
        self.launchAtLoginController = launchAtLoginController
        super.init()
    }

    func install() {
        guard statusItem == nil else {
            return
        }

        let autosaveName = "NotchFlowMainStatusItem"
        let preferredPositionKey = "NSStatusItem Preferred Position \(autosaveName)"
        if UserDefaults.standard.object(forKey: preferredPositionKey) == nil {
            // macOS 26 can otherwise host a newly named status item underneath
            // the rightmost clock region, making a valid item invisible.
            UserDefaults.standard.set(250, forKey: preferredPositionKey)
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = autosaveName
        item.isVisible = true

        if let button = item.button {
            let image = NSImage(
                systemSymbolName: "n.circle.fill",
                accessibilityDescription: "NotchFlow"
            )
            image?.isTemplate = true
            button.image = image
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if !model.activeItems.isEmpty {
            addDisabledItem("NotchFlow", to: menu)
            for workflow in model.visibleItems(limit: 5) {
                addDisabledItem("\(workflow.taskName)  \(workflow.status.label)", to: menu)
            }
            let overflowCount = model.overflowCount(limit: 5)
            if overflowCount > 0 {
                addDisabledItem("+\(overflowCount) 个 workflow", to: menu)
            }
            menu.addItem(.separator())
        }

        addActionItem("显示", action: #selector(showNotch), to: menu)
        addActionItem("收起", action: #selector(hideNotch), to: menu)
        menu.addItem(.separator())
        addActionItem("自动化列表", action: #selector(showAutomationList), to: menu)
        addActionItem("订阅记录", action: #selector(showSubscriptions), to: menu)
        addActionItem("关于 NotchFlow", action: #selector(showDiagnostics), to: menu)

        launchAtLoginController.refresh()
        let launchItem = addActionItem(
            "开机自动启动",
            action: #selector(toggleLaunchAtLogin),
            to: menu
        )
        launchItem.state = launchAtLoginController.isEnabled ? .on : .off
        if let error = launchAtLoginController.lastError {
            addDisabledItem(error, to: menu)
        }

        menu.addItem(.separator())
        addActionItem("退出", action: #selector(quit), to: menu)
    }

    @discardableResult
    private func addActionItem(_ title: String, action: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    private func addDisabledItem(_ title: String, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    @objc private func showNotch() {
        AppServices.shared.windowController.show()
    }

    @objc private func hideNotch() {
        AppServices.shared.windowController.hide()
    }

    @objc private func showAutomationList() {
        AppServices.shared.automationWindowController.show()
    }

    @objc private func showSubscriptions() {
        AppServices.shared.subscriptionWindowController.show()
    }

    @objc private func showDiagnostics() {
        AppServices.shared.diagnosticsWindowController.show()
    }

    @objc private func toggleLaunchAtLogin() {
        launchAtLoginController.setEnabled(!launchAtLoginController.isEnabled)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
