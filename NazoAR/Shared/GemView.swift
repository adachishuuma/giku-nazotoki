import NazoCore
import SwiftUI

extension Gem {
    var name: String {
        switch self {
        case .crystal: "すいしょう"
        case .amethyst: "アメジスト"
        case .sapphire: "サファイア"
        case .emerald: "エメラルド"
        case .ruby: "ルビー"
        case .diamond: "ダイヤモンド"
        }
    }

    /// 明るい面と暗い面の色
    fileprivate var colors: (light: Color, dark: Color) {
        switch self {
        case .crystal: (Color(hex: 0xE8EEF2), Color(hex: 0x9FB2BF))
        case .amethyst: (Color(hex: 0xC79BF2), Color(hex: 0x7B3FB5))
        case .sapphire: (Color(hex: 0x74A8FF), Color(hex: 0x1D4FB8))
        case .emerald: (Color(hex: 0x6FE0A4), Color(hex: 0x0F8A50))
        case .ruby: (Color(hex: 0xFF8593), Color(hex: 0xC0162F))
        case .diamond: (Color(hex: 0xF4FDFF), Color(hex: 0x6CCBEA))
        }
    }
}

/// カットした宝石の絵。豪華な宝石ほど、きらめきが多い
struct GemView: View {
    var gem: Gem
    var size: CGFloat = 44

    var body: some View {
        Canvas { ctx, s in
            let w = s.width, h = s.height
            func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: w * x, y: h * y) }
            func face(_ points: [CGPoint], _ color: Color, _ opacity: Double = 1) {
                var path = Path()
                path.addLines(points)
                path.closeSubpath()
                ctx.fill(path, with: .color(color.opacity(opacity)))
            }
            let (light, dark) = gem.colors
            let l = p(0.08, 0.42), r = p(0.92, 0.42), tl = p(0.28, 0.2), tr = p(0.72, 0.2), bottom = p(0.5, 0.92)
            let ml = p(0.34, 0.42), mr = p(0.66, 0.42)
            face([l, tl, tr, r, bottom], dark)
            face([tl, tr, mr, ml], light)
            face([l, tl, ml], light, 0.55)
            face([r, tr, mr], light, 0.35)
            face([ml, mr, bottom], light, 0.45)
            face([l, ml, bottom], light, 0.2)
            var outline = Path()
            outline.addLines([l, tl, tr, r, bottom])
            outline.closeSubpath()
            ctx.stroke(outline, with: .color(dark), lineWidth: max(1, w * 0.02))
            // きらめき
            let spots = [(0.3, 0.3, 0.1), (0.86, 0.16, 0.09), (0.12, 0.16, 0.07), (0.9, 0.7, 0.07), (0.14, 0.74, 0.06)]
            for (x, y, k) in spots.prefix(gem.rawValue) {
                var star = Path()
                for i in 0..<8 {
                    let a = Double(i) * .pi / 4, radius = i % 2 == 0 ? k : k * 0.3
                    let q = p(x + cos(a) * radius, y + sin(a) * radius)
                    i == 0 ? star.move(to: q) : star.addLine(to: q)
                }
                star.closeSubpath()
                ctx.fill(star, with: .color(PlayStyle.glow))
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(gem.name)
    }
}

/// もらった宝石を並べたもの（1 行 6 こまで）
struct GemRows: View {
    var gems: [EarnedGem]
    var size: CGFloat = 40

    var body: some View {
        VStack(spacing: 6) {
            ForEach(Array(stride(from: 0, to: gems.count, by: 6)), id: \.self) { start in
                HStack(spacing: 6) {
                    ForEach(gems[start..<min(start + 6, gems.count)]) { GemView(gem: $0.gem, size: size) }
                }
            }
        }
    }
}
