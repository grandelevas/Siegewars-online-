import SwiftUI

enum MedievalTheme {
    static let void = Color(red: 0.05, green: 0.045, blue: 0.04)
    static let iron = Color(red: 0.14, green: 0.12, blue: 0.10)
    static let ironRaised = Color(red: 0.20, green: 0.17, blue: 0.13)
    static let slate = Color(red: 0.24, green: 0.25, blue: 0.27)
    static let parchment = Color(red: 0.82, green: 0.74, blue: 0.54)
    static let parchmentDim = Color(red: 0.68, green: 0.60, blue: 0.44)
    static let gold = Color(red: 0.74, green: 0.58, blue: 0.28)
    static let goldSoft = Color(red: 0.62, green: 0.50, blue: 0.26)
    static let crimson = Color(red: 0.52, green: 0.16, blue: 0.16)
    static let moss = Color(red: 0.30, green: 0.38, blue: 0.24)
}

struct MedievalPanel: ViewModifier {
    var corner: CGFloat = 12

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(MedievalTheme.iron.opacity(0.92))
                    .overlay(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [MedievalTheme.gold.opacity(0.7), MedievalTheme.slate.opacity(0.5)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1
                            )
                    )
                    .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
            )
    }
}

extension View {
    func medievalPanel(corner: CGFloat = 12) -> some View {
        modifier(MedievalPanel(corner: corner))
    }
}

struct MedievalBarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(configuration.isPressed ? MedievalTheme.slate : MedievalTheme.ironRaised)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(MedievalTheme.goldSoft.opacity(0.7), lineWidth: 1)
                    )
            )
            .foregroundStyle(MedievalTheme.parchment)
    }
}

struct MedievalSheetBackground: View {
    var body: some View {
        LinearGradient(
            colors: [MedievalTheme.void, MedievalTheme.iron],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}
