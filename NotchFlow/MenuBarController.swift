import AppKit
import NotchFlowCore
import SwiftUI

struct MenuBarContent: View {
    @ObservedObject var model: NotchStatusModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !model.activeItems.isEmpty {
                Text("NotchFlow")
                    .font(.headline)
                ForEach(model.visibleItems(limit: 5)) { item in
                    HStack {
                        Text(item.taskName)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Text(item.status.label)
                            .font(.caption)
                            .foregroundStyle(item.status.accentColor)
                    }
                }
                let overflowCount = model.overflowCount(limit: 5)
                if overflowCount > 0 {
                    Text("+\(overflowCount) 个 workflow")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Divider()
            }
            Button("显示") {
                AppServices.shared.windowController.show()
            }
            Button("收起") {
                AppServices.shared.windowController.hide()
            }
            Divider()
            Button("自动化列表") {
                AppServices.shared.automationWindowController.show()
            }
            Divider()
            Button("退出") {
                NSApp.terminate(nil)
            }
        }
        .frame(width: 220)
        .padding(8)
    }
}
