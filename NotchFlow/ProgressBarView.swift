import NotchFlowCore
import SwiftUI

struct ProgressBarView: View {
    var progress: Double?
    var status: WorkflowDisplayStatus

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.08))

                if let progress {
                    Capsule(style: .continuous)
                        .fill(status.accentColor)
                        .frame(width: max(10, proxy.size.width * progress))
                        .animation(.easeInOut(duration: 0.24), value: progress)
                } else if status == .running {
                    ShimmerView(color: status.accentColor.opacity(0.75))
                        .clipShape(Capsule(style: .continuous))
                } else {
                    Capsule(style: .continuous)
                        .fill(status.accentColor.opacity(status == .idle ? 0.18 : 0.55))
                        .frame(width: status == .idle ? 12 : proxy.size.width)
                }
            }
        }
    }
}
