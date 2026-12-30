import SwiftUI
import UIKit

struct LoadingScreenView: View {
    var progress: Double
    var version: String = "v2.0.11"

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                loadingArt
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.05),
                        Color.black.opacity(0.18),
                        Color.black.opacity(0.72)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(spacing: 10) {
                    Spacer()
                    Text("SiegeWars Online")
                        .font(.system(size: min(42, geo.size.width * 0.055), weight: .heavy, design: .serif))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [
                                    Color(red: 1.0, green: 0.92, blue: 0.62),
                                    MedievalTheme.gold,
                                    Color(red: 0.78, green: 0.52, blue: 0.16)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: .black.opacity(0.75), radius: 8, y: 2)
                    Text(version)
                        .font(.system(size: 12, weight: .bold, design: .serif))
                        .foregroundStyle(MedievalTheme.gold.opacity(0.95))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(Color.black.opacity(0.38))
                                .overlay(Capsule().stroke(MedievalTheme.gold.opacity(0.7), lineWidth: 1))
                        )
                    loadingBar
                        .padding(.horizontal, max(36, geo.size.width * 0.18))
                        .padding(.bottom, 22)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("SiegeWars Online, ładowanie")
    }

    private var loadingArt: some View {
        Group {
            if let image = UIImage(named: "LoadingScreen") ?? bundledJPEG {
                Image(uiImage: image)
                    .resizable()
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.42, green: 0.62, blue: 0.86),
                        Color(red: 0.28, green: 0.46, blue: 0.28)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }

    private var bundledJPEG: UIImage? {
        guard let url = Bundle.main.url(forResource: "LoadingScreen", withExtension: "jpg") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    private var loadingBar: some View {
        let clamped = min(1, max(0.08, progress))
        return VStack(spacing: 6) {
            GeometryReader { bar in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.black.opacity(0.45))
                        .overlay(Capsule().stroke(MedievalTheme.gold.opacity(0.75), lineWidth: 1.2))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.98, green: 0.86, blue: 0.42),
                                    MedievalTheme.goldSoft,
                                    Color(red: 0.72, green: 0.46, blue: 0.12)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(12, bar.size.width * clamped))
                        .shadow(color: MedievalTheme.gold.opacity(0.55), radius: 6)
                }
            }
            .frame(height: 10)
            Text("Wczytywanie królestwa…")
                .font(.system(size: 11, weight: .semibold, design: .serif))
                .foregroundStyle(.white.opacity(0.9))
        }
    }
}
