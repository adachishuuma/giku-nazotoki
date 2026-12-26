import SwiftUI

/// 宝の地図の紙：ふちが焼けた古い紙に、うすい道とバツ印
struct MapPaper: View {
    static let ink = Color(hex: 0x4A3115)
    static let red = Color(hex: 0xA32A1C)
    static let base = Color(hex: 0xF3E2B8)

    /// 手で書いたような丸い文字（端末の文字の大きさに合わせて変わる）
    static func font(_ style: Font.TextStyle) -> Font {
        .custom("HiraMaruProN-W4", size: style == .title2 ? 22 : 20, relativeTo: style).bold()
    }

    var body: some View {
        ZStack {
            Self.base
            Canvas { ctx, size in
                // 紙のしみ（いつも同じ所に出るように、決まった並び）
                for (x, y, r) in [(0.12, 0.2, 70.0), (0.9, 0.35, 90), (0.25, 0.8, 110), (0.8, 0.92, 80)] {
                    let c = CGPoint(x: size.width * x, y: size.height * y)
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                             with: .radialGradient(Gradient(colors: [Color(hex: 0xC9A25E).opacity(0.35), .clear]), center: c, startRadius: 0, endRadius: r))
                }
                // 下のほうに、宝へつづく道
                var road = Path()
                road.move(to: CGPoint(x: size.width * 0.08, y: size.height - 16))
                road.addCurve(to: CGPoint(x: size.width * 0.84, y: size.height - 34), control1: CGPoint(x: size.width * 0.35, y: size.height - 80),
                              control2: CGPoint(x: size.width * 0.55, y: size.height + 14))
                ctx.stroke(road, with: .color(MapInk.line), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [8, 12]))
                let x = CGPoint(x: size.width * 0.9, y: size.height - 38)
                var cross = Path()
                cross.move(to: CGPoint(x: x.x - 11, y: x.y - 11)); cross.addLine(to: CGPoint(x: x.x + 11, y: x.y + 11))
                cross.move(to: CGPoint(x: x.x + 11, y: x.y - 11)); cross.addLine(to: CGPoint(x: x.x - 11, y: x.y + 11))
                ctx.stroke(cross, with: .color(MapInk.cross), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            }
        }
        // 焼けたふち
        .overlay { Rectangle().strokeBorder(Color(hex: 0x7A4A1C).opacity(0.75), lineWidth: 16).blur(radius: 14) }
        .clipped()
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

private enum MapInk {
    static let line = Color(hex: 0x4A3115).opacity(0.22)
    static let cross = Color(hex: 0xA32A1C).opacity(0.18)
}

/// 問題の文を囲む、すみに飾りのある二重の枠
struct MapFrame: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Color(hex: 0xFFF6DC).opacity(0.7))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(MapPaper.ink.opacity(0.75), lineWidth: 2.5))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(MapPaper.ink.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])).padding(8))
            .overlay {
                VStack {
                    HStack { gem(-5, -6); Spacer(); gem(5, -6) }
                    Spacer()
                    HStack { gem(-5, 6); Spacer(); gem(5, 6) }
                }
            }
            .accessibilityHidden(true)
    }

    private func gem(_ x: CGFloat, _ y: CGFloat) -> some View {
        Image(systemName: "diamond.fill").font(.system(size: 13)).foregroundStyle(MapPaper.red).offset(x: x, y: y)
    }
}
