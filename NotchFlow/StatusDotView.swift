import NotchFlowCore
import SwiftUI

struct StatusDotView: View {
    var status: WorkflowDisplayStatus
    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(status.accentColor)
            .frame(width: 10, height: 10)
            .shadow(color: status.accentColor.opacity(0.55), radius: pulse ? 9 : 4)
            .scaleEffect(pulse ? 1.22 : 0.86)
            .opacity(status == .idle ? 0.55 : 1)
            .animation(.easeInOut(duration: 1.08).repeatForever(autoreverses: true), value: pulse)
            .onAppear {
                pulse = true
            }
            .onChange(of: status) { _ in
                pulse.toggle()
            }
    }
}
