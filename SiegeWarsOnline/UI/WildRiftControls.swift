import SwiftUI

struct VirtualThumbstick: View {
    var onChange: (CGSize) -> Void
    @State private var knob = CGSize.zero
    private let radius: CGFloat = 62

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.28))
                .overlay(Circle().stroke(MedievalTheme.gold.opacity(0.7), lineWidth: 2))
                .frame(width: radius * 2, height: radius * 2)
            Circle()
                .fill(MedievalTheme.gold.opacity(0.92))
                .frame(width: 54, height: 54)
                .offset(knob)
        }
        .frame(width: radius * 2 + 12, height: radius * 2 + 12)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let mag = max(hypot(dx, dy), 0.001)
                    let clamped = min(mag, radius)
                    knob = CGSize(width: dx / mag * clamped, height: dy / mag * clamped)
                    onChange(CGSize(width: knob.width / radius, height: -knob.height / radius))
                }
                .onEnded { _ in
                    knob = .zero
                    onChange(.zero)
                }
        )
        .accessibilityLabel("Joystick zwiadowcy")
    }
}

struct WildRiftActionButton: View {
    var title: String
    var systemImage: String
    var tint: Color
    var enabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .bold))
                Text(title)
                    .font(.system(size: 10, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .frame(width: 68, height: 68)
            .background(
                Circle()
                    .fill(tint.opacity(enabled ? 0.92 : 0.38))
                    .overlay(Circle().stroke(Color.white.opacity(0.55), lineWidth: 2))
            )
        }
        .disabled(!enabled)
        .buttonStyle(.plain)
    }
}
