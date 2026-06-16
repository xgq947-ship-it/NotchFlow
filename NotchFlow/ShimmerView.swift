import SwiftUI

struct ShimmerView: View {
    var color: Color
    @State private var phase = false

    var body: some View {
        GeometryReader { proxy in
            LinearGradient(
                colors: [.clear, color, .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: max(120, proxy.size.width * 0.42), height: proxy.size.height)
            .offset(x: phase ? proxy.size.width : -proxy.size.width * 0.52)
            .animation(.linear(duration: 1.55).repeatForever(autoreverses: false), value: phase)
            .onAppear {
                phase = true
            }
        }
    }
}
