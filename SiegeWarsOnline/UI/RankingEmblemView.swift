import SwiftUI
import SiegeWarsCore

struct RankingEmblemView: View {
    let ranking: RankingState
    var side: CGFloat = 34
    var showsCount: Bool = true

    var body: some View {
        HStack(spacing: 4) {
            Canvas { context, size in
                drawCrest(context: &context, size: size)
            }
            .frame(width: side, height: side)
            if showsCount {
                Text("\(ranking.completedEmblems)")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(MedievalTheme.gold)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(
                        Capsule()
                            .fill(Color.black.opacity(0.35))
                    )
                    .accessibilityLabel("Zebrane herby: \(ranking.completedEmblems)")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ranking: \(ranking.completedEmblems) znaków, \(ranking.currentElements) z 3 elementów następnego znaku")
        .help("Pełny znak rankingowy to miecz i dwa wieńce. Zebrane elementy: \(ranking.currentElements)/3.")
    }

    private func drawCrest(context: inout GraphicsContext, size: CGSize) {
        let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1.2, dy: 1.2)
        let shield = shieldPath(in: rect)
        context.fill(shield, with: .linearGradient(
            Gradient(colors: [
                Color(red: 0.28, green: 0.20, blue: 0.12),
                Color(red: 0.16, green: 0.12, blue: 0.08)
            ]),
            startPoint: CGPoint(x: rect.midX, y: rect.minY),
            endPoint: CGPoint(x: rect.midX, y: rect.maxY)
        ))
        context.stroke(shield, with: .color(MedievalTheme.gold.opacity(0.92)), lineWidth: 1.4)

        let inner = rect.insetBy(dx: size.width * 0.12, dy: size.height * 0.14)
        let lit = max(0, min(3, ranking.currentElements))
        drawLaurel(context: &context, in: inner, mirrored: false, filled: lit >= 2)
        drawSword(context: &context, in: inner, filled: lit >= 1)
        drawLaurel(context: &context, in: inner, mirrored: true, filled: lit >= 3)
    }

    private func shieldPath(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 3, y: rect.minY + 2))
        path.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.minY + 2))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - 1, y: rect.minY + 8),
            control: CGPoint(x: rect.maxX, y: rect.minY + 2)
        )
        path.addLine(to: CGPoint(x: rect.maxX - 2, y: rect.midY + 2))
        path.addQuadCurve(
            to: CGPoint(x: rect.midX, y: rect.maxY),
            control: CGPoint(x: rect.maxX - 1, y: rect.maxY - 4)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + 2, y: rect.midY + 2),
            control: CGPoint(x: rect.minX + 1, y: rect.maxY - 4)
        )
        path.addLine(to: CGPoint(x: rect.minX + 1, y: rect.minY + 8))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + 3, y: rect.minY + 2),
            control: CGPoint(x: rect.minX, y: rect.minY + 2)
        )
        path.closeSubpath()
        return path
    }

    private func drawSword(context: inout GraphicsContext, in rect: CGRect, filled: Bool) {
        let cx = rect.midX
        let bladeTop = rect.minY + 1
        let bladeBottom = rect.maxY - rect.height * 0.28
        var blade = Path()
        blade.move(to: CGPoint(x: cx, y: bladeTop))
        blade.addLine(to: CGPoint(x: cx + rect.width * 0.07, y: bladeTop + 4))
        blade.addLine(to: CGPoint(x: cx + rect.width * 0.055, y: bladeBottom))
        blade.addLine(to: CGPoint(x: cx - rect.width * 0.055, y: bladeBottom))
        blade.addLine(to: CGPoint(x: cx - rect.width * 0.07, y: bladeTop + 4))
        blade.closeSubpath()

        var guardPath = Path()
        let guardY = bladeBottom
        guardPath.addRoundedRect(
            in: CGRect(x: cx - rect.width * 0.18, y: guardY - 1.2, width: rect.width * 0.36, height: 2.6),
            cornerSize: CGSize(width: 1, height: 1)
        )
        var grip = Path()
        grip.addRoundedRect(
            in: CGRect(x: cx - 1.3, y: guardY + 1.2, width: 2.6, height: rect.height * 0.16),
            cornerSize: CGSize(width: 1, height: 1)
        )
        var pommel = Path()
        pommel.addEllipse(in: CGRect(x: cx - 2.1, y: rect.maxY - 4.4, width: 4.2, height: 4.2))

        if filled {
            context.fill(blade, with: .color(MedievalTheme.gold))
            context.fill(guardPath, with: .color(Color(red: 0.98, green: 0.84, blue: 0.38)))
            context.fill(grip, with: .color(Color(red: 0.72, green: 0.48, blue: 0.18)))
            context.fill(pommel, with: .color(MedievalTheme.gold))
        } else {
            context.stroke(blade, with: .color(Color.white.opacity(0.28)), lineWidth: 1)
            context.stroke(guardPath, with: .color(Color.white.opacity(0.22)), lineWidth: 1)
            context.stroke(grip, with: .color(Color.white.opacity(0.22)), lineWidth: 1)
            context.stroke(pommel, with: .color(Color.white.opacity(0.22)), lineWidth: 1)
        }
    }

    private func drawLaurel(context: inout GraphicsContext, in rect: CGRect, mirrored: Bool, filled: Bool) {
        let color = filled ? MedievalTheme.gold : Color.white.opacity(0.26)
        let sign: CGFloat = mirrored ? 1 : -1
        let originX = rect.midX + sign * rect.width * 0.16
        var stem = Path()
        stem.move(to: CGPoint(x: originX, y: rect.maxY - 3))
        stem.addQuadCurve(
            to: CGPoint(x: originX + sign * rect.width * 0.22, y: rect.minY + 3),
            control: CGPoint(x: originX + sign * rect.width * 0.30, y: rect.midY)
        )
        context.stroke(stem, with: .color(color), lineWidth: filled ? 1.5 : 1)

        for i in 0..<5 {
            let t = CGFloat(i) / 4
            let y = rect.maxY - 5 - t * (rect.height - 10)
            let x = originX + sign * (4 + t * rect.width * 0.16)
            var leaf = Path()
            let leafW: CGFloat = 5.2
            let leafH: CGFloat = 2.6
            leaf.addEllipse(in: CGRect(x: x - leafW / 2, y: y - leafH / 2, width: leafW, height: leafH))
            if filled {
                context.fill(leaf, with: .color(color.opacity(0.95)))
            } else {
                context.stroke(leaf, with: .color(color), lineWidth: 0.8)
            }
        }
    }
}
