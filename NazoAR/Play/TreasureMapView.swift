import NazoCore
import SwiftUI

/// 宝の地図：解くほど霧が晴れて、道が先へのびる。
/// 仕掛けの謎は、なぞめいたことばだけ見せる。場所とやり方は、ヒントを開いたときだけ。
struct TreasureMapView: View {
    var vm: PlayViewModel
    @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 118

    private static let ink = Color(hex: 0x4A3115)
    private static let paper = Color(hex: 0xF3E2B8)
    private static let inset: CGFloat = 50

    var body: some View {
        let spots = vm.engine.mapSpots(in: vm.state)
        let gems = Dictionary(uniqueKeysWithValues: vm.gems.map { ($0.id, $0.gem) })
        let next = vm.engine.nextStep(in: vm.state)?.id
        VStack(spacing: 8) {
            if let text = vm.nextStepText {
                Text("👉 \(text)")
                    .font(.headline)
                    .foregroundStyle(Self.ink)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(10)
                    .background(Self.paper, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(PlayStyle.gold, lineWidth: 3))
                    .padding(.horizontal, 16)
            }
            map(spots, gems: gems, next: next)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func map(_ spots: [MapSpot], gems: [String: Gem], next: String?) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(spots.enumerated()), id: \.element.id) { i, spot in
                        row(spot, left: i % 2 == 0, gem: gems[spot.id])
                            .frame(height: rowHeight)
                            .id(spot.id)
                    }
                }
                .background { path(spots) }
                .padding(.vertical, 8)
                .background(Self.paper, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Self.ink.opacity(0.35), lineWidth: 3))
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }
            .onAppear { if let next { proxy.scrollTo(next, anchor: .center) } }
        }
    }

    /// 印と印をつなぐ道。通った所は実線、この先は点線
    private func path(_ spots: [MapSpot]) -> some View {
        let rowHeight = rowHeight, inset = Self.inset, ink = Self.ink
        return Canvas { ctx, size in
            func center(_ i: Int) -> CGPoint {
                CGPoint(x: i % 2 == 0 ? inset : size.width - inset, y: rowHeight * (CGFloat(i) + 0.5))
            }
            for i in spots.indices.dropLast() {
                let a = center(i), b = center(i + 1)
                var p = Path()
                p.move(to: a)
                p.addCurve(to: b, control1: CGPoint(x: a.x, y: b.y), control2: CGPoint(x: b.x, y: a.y))
                let walked = spots[i].status == .solved
                ctx.stroke(p, with: .color(ink.opacity(walked ? 0.75 : spots[i + 1].status == .fog ? 0.15 : 0.35)),
                           style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: walked ? [] : [3, 11]))
            }
        }
        .accessibilityHidden(true)
    }

    private func row(_ s: MapSpot, left: Bool, gem: Gem?) -> some View {
        HStack(spacing: 12) {
            if left { mark(s, gem: gem) }
            VStack(alignment: left ? .leading : .trailing, spacing: 2) {
                Text(s.title).font(.subheadline.bold())
                Text(detail(s, gem: gem)).font(.caption)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
                if s.status == .gimmick {
                    Button { vm.open(.hint(s.id)) } label: {
                        Text("💡ヒント").font(.caption.bold()).padding(.horizontal, 10).frame(minHeight: 34)
                            .background(.white.opacity(0.7), in: Capsule())
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(s.title)のヒント")
                }
                if s.kind == .gate, s.status == .open {
                    Button { vm.open(.question(s.id)) } label: { Text(vm.answerSheet(s.id) == nil ? "答えを入れる" : "問題用紙を開く").font(.caption.bold()).foregroundStyle(.white) }
                        .buttonStyle(.borderedProminent)
                        .tint(PlayStyle.blue)
                }
            }
            .multilineTextAlignment(left ? .leading : .trailing)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Self.paper.opacity(0.85), in: RoundedRectangle(cornerRadius: 8))
            .opacity(s.status == .fog ? 0.45 : 1)
            .frame(maxWidth: .infinity, alignment: left ? .leading : .trailing)
            if !left { mark(s, gem: gem) }
        }
        .foregroundStyle(Self.ink)
        .padding(.horizontal, Self.inset - 30)
        .accessibilityElement(children: s.kind == .gate || s.status == .gimmick ? .contain : .combine)
    }

    @ViewBuilder
    private func mark(_ s: MapSpot, gem: Gem?) -> some View {
        ZStack {
            Circle().fill(s.status == .solved ? Color.white : s.status == .fog ? Color(hex: 0xE5D6AE) : PlayStyle.gold)
            Circle().strokeBorder(Self.ink.opacity(s.status == .fog ? 0.25 : 0.6), lineWidth: 2)
            if let gem {
                GemView(gem: gem, size: 42)
            } else {
                Image(systemName: icon(s)).font(.system(size: 22, weight: .bold)).opacity(s.status == .fog ? 0.45 : 1)
            }
        }
        .frame(width: 60, height: 60)
        .accessibilityHidden(true)
    }

    private func icon(_ s: MapSpot) -> String {
        switch (s.status, s.kind) {
        case (.fog, _): "cloud.fill"
        case (.solved, .gate): "lock.open.fill"
        case (_, .gate): "lock.fill"
        case (.gimmick, _): "questionmark"
        case (_, .finale): "xmark"
        default: "sparkle.magnifyingglass"
        }
    }

    private func detail(_ s: MapSpot, gem: Gem?) -> String {
        let place = s.placeLabel.map { "📍\($0)" }
        switch s.status {
        case .fog: return "まだ霧の中"
        case .gimmick: return s.guide ?? "何かが かくれているみたい…"
        case .open:
            guard s.kind == .gate else { return "部屋のどこかで 光っているよ" }
            // ヒントの言葉のターン：並べた文字はヒント。そのとおりにやると答えが出る
            return "解いた答えを、問題用紙の マスに 書いてみよう"
        case .solved: return [place, gem.map { "\($0.name)をゲット！" } ?? "先へ進んだ！"].compactMap { $0 }.joined(separator: "\n")
        }
    }
}
