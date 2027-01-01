import SwiftUI
import UIKit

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

struct MedievalTileButton: View {
    var title: String
    var systemImage: String
    var assetIcon: String? = nil
    var tint: Color = MedievalTheme.goldSoft
    var enabled: Bool = true
    var selected: Bool = false
    var compact: Bool = false
    var fillsWidth: Bool = false
    var iconOnly: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: compact ? 3 : 5) {
                if let assetIcon {
                    Image(uiImage: MedievalArtCache.shared.uiImage(assetIcon))
                        .resizable()
                        .scaledToFit()
                        .frame(width: compact ? 16 : 20, height: compact ? 16 : 20)
                } else {
                    Image(systemName: systemImage)
                        .font(.system(size: iconOnly ? (compact ? 18 : 20) : (compact ? 15 : 18), weight: .bold))
                }
                if !iconOnly {
                    Text(title)
                        .font(.system(size: compact ? 10 : 11, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .foregroundStyle(.white)
            .frame(minWidth: compact ? 50 : 70, maxWidth: fillsWidth ? .infinity : nil, minHeight: compact ? 42 : 58)
            .padding(.horizontal, compact ? 5 : 8)
            .padding(.vertical, compact ? 4 : 7)
            .background(tileBackground)
            .opacity(enabled ? 1 : 0.42)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(title)
    }

    private var tileBackground: some View {
        let fill = selected ? MedievalTheme.gold : tint
        return RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [fill.opacity(0.96), fill.opacity(0.72)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? Color.white.opacity(0.85) : MedievalTheme.gold.opacity(0.9), lineWidth: selected ? 2.2 : 1.5)
            )
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.22))
                    .frame(height: 8)
                    .padding(.horizontal, 8)
                    .padding(.top, 4)
            }
            .shadow(color: MedievalTheme.woodDark.opacity(0.32), radius: 3, y: 2)
    }
}

struct MedievalBarButtonStyle: ButtonStyle {
    var tint: Color = MedievalTheme.moss
    var systemImage: String? = nil

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .bold))
            }
            configuration.label
        }
        .font(.caption.weight(.heavy))
        .frame(maxWidth: .infinity, minHeight: 36)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(configuration.isPressed ? 0.75 : 1), tint.opacity(0.78)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(MedievalTheme.gold, lineWidth: 1.5)
                )
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.22))
                        .frame(height: 8)
                        .padding(.horizontal, 6)
                        .padding(.top, 3)
                }
        )
        .foregroundStyle(.white)
        .shadow(color: MedievalTheme.woodDark.opacity(0.35), radius: 0, y: 1)
        .opacity(configuration.isPressed ? 0.92 : 1)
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
