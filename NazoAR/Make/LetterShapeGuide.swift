import NazoCore
import SwiftUI

/// 光を結んだ線の形を答えにするときの、置き方の見本。1 本の線で書ける文字だけ
struct LetterShapeGuide: View {
    var letter: String
    /// 結ぶ順の小問の名前
    var names: [String]

    /// 書く順の点（左上が 0,0、右下が 1,1）
    private static let shapes: [String: [(Double, Double)]] = [
        "c": [(1, 0), (0, 0), (0, 1), (1, 1)], "l": [(0, 0), (0, 1), (1, 1)], "m": [(0, 1), (0, 0), (0.5, 0.6), (1, 0), (1, 1)],
        "n": [(0, 1), (0, 0), (1, 1), (1, 0)], "s": [(1, 0), (0, 0), (0, 0.5), (1, 0.5), (1, 1), (0, 1)],
        "u": [(0, 0), (0, 1), (1, 1), (1, 0)], "v": [(0, 0), (0.5, 1), (1, 0)], "w": [(0, 0), (0.25, 1), (0.5, 0.4), (0.75, 1), (1, 0)],
        "z": [(0, 0), (1, 0), (0, 1), (1, 1)],
        "2": [(0, 0), (1, 0), (1, 0.5), (0, 0.5), (0, 1), (1, 1)], "5": [(1, 0), (0, 0), (0, 0.5), (1, 0.5), (1, 1), (0, 1)],
        "7": [(0, 0), (1, 0), (0.3, 1)],
    ]

    var body: some View {
        if let points = Self.shapes[Answers.normalize(letter)] {
            let fits = points.count == names.count
            VStack(alignment: .leading, spacing: 10) {
                Text(fits ? "「\(letter)」に見える 置き方" : "「\(letter)」は、小問を \(points.count)つ 結ぶと作れます（今は \(names.count)つ）")
                    .font(.subheadline.bold())
                    .foregroundStyle(fits ? Color.primary : PlayStyle.goldText)
                GeometryReader { geo in
                    let size = geo.size
                    let at: (Int) -> CGPoint = { i in
                        CGPoint(x: size.width / 2 + (points[i].0 - 0.5) * 130, y: 26 + points[i].1 * (size.height - 58))
                    }
                    Path { p in
                        p.move(to: at(0))
                        for i in points.indices.dropFirst() { p.addLine(to: at(i)) }
                    }
                    .stroke(PlayStyle.gold, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    ForEach(points.indices, id: \.self) { i in
                        Text("\(i + 1)").font(.system(size: 14, weight: .bold)).foregroundStyle(.black)
                            .frame(width: 26, height: 26)
                            .background(PlayStyle.glow, in: Circle())
                            .overlay(Circle().strokeBorder(.black.opacity(0.5)))
                            .overlay(alignment: points[i].0 < 0.5 ? .trailing : .leading) {
                                if fits {
                                    Text(names[i]).font(.caption2.bold()).fixedSize()
                                        .frame(width: 0, alignment: points[i].0 < 0.5 ? .trailing : .leading)
                                        .offset(x: points[i].0 < 0.5 ? -30 : 30)
                                }
                            }
                            .position(at(i))
                    }
                }
                .frame(height: 170)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("「\(letter)」の形に見える置き方の見本。点は \(points.count) つ")
        }
    }
}
