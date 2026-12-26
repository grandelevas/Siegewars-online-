import SwiftUI

enum MedievalTheme {
    static let void = Color(red: 0.42, green: 0.72, blue: 0.38)
    static let iron = Color(red: 0.62, green: 0.40, blue: 0.20)
    static let ironRaised = Color(red: 0.74, green: 0.50, blue: 0.26)
    static let slate = Color(red: 0.28, green: 0.46, blue: 0.78)
    static let parchment = Color.white
    static let parchmentDim = Color.white.opacity(0.82)
    static let gold = Color(red: 0.96, green: 0.78, blue: 0.28)
    static let goldSoft = Color(red: 0.86, green: 0.64, blue: 0.22)
    static let crimson = Color(red: 0.86, green: 0.22, blue: 0.22)
    static let moss = Color(red: 0.28, green: 0.68, blue: 0.32)
    static let royal = Color(red: 0.20, green: 0.42, blue: 0.82)
    static let wood = Color(red: 0.58, green: 0.36, blue: 0.18)
    static let woodDark = Color(red: 0.42, green: 0.24, blue: 0.12)
}

struct MedievalPanel: ViewModifier {
    var corner: CGFloat = 12

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [MedievalTheme.ironRaised, MedievalTheme.wood],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [MedievalTheme.gold, MedievalTheme.goldSoft],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 2.5
                            )
                    )
                    .shadow(color: MedievalTheme.woodDark.opacity(0.38), radius: 8, y: 4)
                    .overlay(alignment: .top) {
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .fill(Color.white.opacity(0.10))
                            .frame(height: 10)
                            .padding(.horizontal, 8)
                            .padding(.top, 3)
                    }
            )
    }
}

extension View {
    func medievalPanel(corner: CGFloat = 12) -> some View {
        modifier(MedievalPanel(corner: corner))
    }

    func clashText() -> some View {
        self
            .foregroundStyle(.white)
            .shadow(color: MedievalTheme.woodDark.opacity(0.7), radius: 0, y: 1)
    }
}

struct MedievalBarButtonStyle: ButtonStyle {
    var tint: Color = MedievalTheme.moss

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.weight(.heavy))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(configuration.isPressed ? 0.75 : 1), tint.opacity(0.78)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(MedievalTheme.gold, lineWidth: 1.5)
                    )
                    .overlay(alignment: .top) {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white.opacity(0.22))
                            .frame(height: 8)
                            .padding(.horizontal, 6)
                            .padding(.top, 3)
                    }
            )
            .foregroundStyle(.white)
            .shadow(color: MedievalTheme.woodDark.opacity(0.35), radius: 0, y: 1)
    }
}

struct MedievalSheetBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.55, green: 0.78, blue: 0.42), Color(red: 0.46, green: 0.68, blue: 0.36)],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}
