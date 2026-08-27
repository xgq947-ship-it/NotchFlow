import NotchFlowCore
import SwiftUI

@main
@MainActor
struct NotchFlowApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let services = AppServices.shared

    var body: some Scene {
        // AppKit owns the status item. It has a stable `autosaveName`, avoiding
        // the generic `Item-0` visibility record used by the old MenuBarExtra.
        Settings {
            VStack(alignment: .leading, spacing: 8) {
                Text("NotchFlow")
                    .font(.title2.weight(.semibold))
                Text("版本 \(ReleaseInfo.version) (\(ReleaseInfo.build))")
                    .foregroundStyle(.secondary)
                Text("显示 workflow 运行状态，并在本机保存订阅到期记录。关闭后会停止监听 workflow。")
                    .foregroundStyle(.secondary)
            }
            .padding(24)
            .frame(width: 420)
        }
    }
}
