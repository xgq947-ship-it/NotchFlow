import NotchFlowCore
import SwiftUI

struct StatusDotView: View {
    var status: WorkflowDisplayStatus
    @State private var pulse = false

    // 仅进行中/等待人工才呼吸脉动；成功/失败/空闲用静止实心点，避免"已结束还在闪"。
    private var shouldPulse: Bool {
        status == .running || status == .waiting
    }

    var body: some View {
        Circle()
            .fill(status.accentColor)
            .frame(width: 10, height: 10)
            .shadow(color: status.accentColor.opacity(0.55), radius: shouldPulse && pulse ? 9 : 4)
            .scaleEffect(shouldPulse ? (pulse ? 1.22 : 0.86) : 1.0)
            .opacity(status == .idle ? 0.5 : 1)
            .animation(
                shouldPulse
                    ? .easeInOut(duration: 1.08).repeatForever(autoreverses: true)
                    : .easeOut(duration: 0.2),
                value: pulse
            )
            .onAppear {
                pulse = shouldPulse
            }
            .onChange(of: status) { _ in
                pulse = shouldPulse
            }
    }
}
