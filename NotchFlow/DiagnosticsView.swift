import NotchFlowCore
import SwiftUI

struct DiagnosticsView: View {
    let snapshot: DiagnosticsSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("NotchFlow")
                    .font(.title2.weight(.semibold))
                Text("workflow 状态接收与显示")
                    .foregroundStyle(.secondary)
            }

            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
                diagnosticRow("版本号", snapshot.version)
                diagnosticRow("Build", snapshot.build)
                diagnosticRow("接口版本", snapshot.interfaceVersion)
                diagnosticRow("inbox 监听", snapshot.isInboxListening ? "运行中" : "未运行")
                diagnosticRow("开机自动启动", snapshot.launchAtLoginEnabled ? "开启" : "关闭")
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("路径")
                    .font(.headline)
                Text(snapshot.appPathLine)
                Text(snapshot.inboxPathLine)
                Text(snapshot.lockPathLine)
            }
            .font(.system(.body, design: .monospaced))
            .textSelection(.enabled)
        }
        .padding(24)
        .frame(width: 620, alignment: .leading)
    }

    private func diagnosticRow(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
            Text(value)
                .textSelection(.enabled)
        }
    }
}
