import NazoCore
import SwiftUI

/// アイテムの絵。カギのかけらは割れた星、かけらを合わせたカギは星のカギとして描く。ほかは絵文字。
struct ItemIconView: View {
    var course: Course
    var id: String
    var size: CGFloat
    /// もう持っているかけら（うすく一緒に見せる）
    var owned: Set<String> = []

    var body: some View {
        if let pieces = course.keyPieces(with: id), pieces.count > 1 {
            StarPiecesView(total: pieces.count,
                           bright: indices(pieces) { $0 == id },
                           pale: indices(pieces) { $0 != id && owned.contains($0) })
                .frame(width: size * 1.3, height: size * 1.3)
        } else if let pieces = course.keyPieces(forKey: id), pieces.count > 1 {
            ZStack {
                StarPiecesView(total: 1, bright: [0])
                Text("🗝️").font(.system(size: size * 0.5)).offset(y: size * 0.06)
            }
            .frame(width: size * 1.3, height: size * 1.3)
        } else {
            Text(course.item(id)?.icon ?? "").font(.system(size: size))
        }
    }

    private func indices(_ pieces: [String], _ test: (String) -> Bool) -> Set<Int> {
        Set(pieces.indices.filter { test(pieces[$0]) })
    }
}

/// 合わせる台。同じカギのかけらだけなら、1 つの星にはめていく。ほかは「＋」で並べる
struct CombineTableView: View {
    var course: Course
    var ids: [String]

    var body: some View {
        if let first = ids.first, let pieces = course.keyPieces(with: first), pieces.count > 1, ids.allSatisfy(pieces.contains) {
            StarPiecesView(total: pieces.count, bright: Set(pieces.indices.filter { ids.contains(pieces[$0]) }))
                .frame(width: 84, height: 84)
                .accessibilityLabel("かけら \(ids.count) / \(pieces.count)")
        } else {
            HStack(spacing: 6) {
                ForEach(Array(ids.enumerated()), id: \.offset) { i, id in
                    if i > 0 { Text("＋").bold() }
                    ItemIconView(course: course, id: id, size: 28)
                }
            }
        }
    }
}

/// total 個に割れた星。bright は金色、pale はうすい金色、残りは輪郭だけ
struct StarPiecesView: View {
    var total: Int
    var bright: Set<Int>
    var pale: Set<Int> = []

    private static let edge = Color(hex: 0x8A5A00)

    var body: some View {
        ZStack {
            StarPiece(index: 0, total: 1)
                .fill(Color.gray.opacity(0.15))
            StarPiece(index: 0, total: 1)
                .stroke(Color.gray.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            ForEach(0..<max(total, 1), id: \.self) { i in
                if bright.contains(i) || pale.contains(i) {
                    let piece = StarPiece(index: i, total: total)
                    piece.fill(LinearGradient(colors: [Color(hex: 0xFFE27A), Color(hex: 0xF4A900)], startPoint: .top, endPoint: .bottom))
                        .overlay { piece.stroke(Self.edge, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round)) }
                        .opacity(bright.contains(i) ? 1 : 0.4)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// 星を中心からぎざぎざに割った 1 切れ。となりの切れと割れ目がぴったり合う
struct StarPiece: Shape {
    var index: Int
    var total: Int

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.04)
        let r = min(rect.width, rect.height) * 0.5
        func at(_ angle: Double, _ radius: Double, _ side: Double = 0) -> CGPoint {
            CGPoint(x: c.x + cos(angle) * radius - sin(angle) * side, y: c.y + sin(angle) * radius + cos(angle) * side)
        }
        var star = Path()
        star.addLines((0..<10).map { at(-.pi / 2 + Double($0) * .pi / 5, $0 % 2 == 0 ? r : r * 0.5) })
        star.closeSubpath()
        guard total > 1 else { return star }

        let step = 2 * Double.pi / Double(total)
        func cut(_ k: Int) -> [CGPoint] {
            let a = -.pi / 2 + step * Double(k % total)
            return [at(a, r * 0.22, r * 0.07), at(a, r * 0.42, -r * 0.07), at(a, r * 0.62, r * 0.07), at(a, r * 0.82, 0), at(a, r * 2)]
        }
        let start = -.pi / 2 + step * Double(index)
        var wedge = Path()
        wedge.move(to: c)
        cut(index).forEach { wedge.addLine(to: $0) }
        for i in 1..<8 { wedge.addLine(to: at(start + step * Double(i) / 8, r * 2)) }
        cut(index + 1).reversed().forEach { wedge.addLine(to: $0) }
        wedge.closeSubpath()
        return star.intersection(wedge)
    }
}
