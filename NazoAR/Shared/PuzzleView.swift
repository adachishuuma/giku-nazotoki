import NazoCore
import SwiftUI

/// 暗号の紙を描く。問題カード・ノート・作る画面で同じものを使う。
/// marks を渡すと、数独に数字を入れたり、迷路のますに色を付けたりできる（ますの番号 → 入れた数）。
struct PuzzleView: View {
    var puzzle: Puzzle
    var marks: Binding<[Int: Int]>?
    /// 1 ますのいちばん大きいとき
    var side: CGFloat = 52
    @State private var selected: Int?

    var body: some View {
        VStack(spacing: side * 0.25) {
            ForEach(Array(puzzle.blocks.enumerated()), id: \.offset) { _, b in
                if let t = b.text {
                    Text(t)
                        .font(.custom("HiraMaruProN-W4", size: side * 0.42, relativeTo: .title3).bold())
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let rows = b.rows {
                    if b.style == .plain, b.input == nil, rows.joined().contains(where: { ($0.text?.count ?? 0) > 6 }) {
                        lines(rows)
                    } else {
                        grid(b, rows)
                    }
                }
            }
            // さわる道具は紙のいちばん下。紙の形が変わらないので、書きこみの位置がずれない
            if let marks, let n = puzzle.blocks.lazy.compactMap(\.input).first {
                if n > 0 { pad(n, marks) } else {
                    HStack {
                        Text("ますを タップすると 色が つくよ").font(.caption)
                        if !marks.wrappedValue.isEmpty {
                            Button("色を けす") { marks.wrappedValue = [:] }
                                .buttonStyle(TextButtonStyle(color: MapPaper.red)).font(.caption.bold())
                        }
                    }
                }
            }
        }
        .foregroundStyle(MapPaper.ink)
    }

    /// ますに入りきらない長い文がある表：ますにせず、折り返して書く
    private func lines(_ rows: [[PuzzleCell]]) -> some View {
        Grid(alignment: .leading, horizontalSpacing: side * 0.25, verticalSpacing: side * 0.3) {
            ForEach(rows.indices, id: \.self) { r in
                GridRow {
                    ForEach(rows[r].indices, id: \.self) { c in
                        Text(rows[r][c].text ?? "")
                            .font(.custom("HiraMaruProN-W4", size: side * 0.42, relativeTo: .title3).bold())
                            .fixedSize(horizontal: (rows[r][c].text?.count ?? 0) <= 6, vertical: true)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func grid(_ b: PuzzleBlock, _ rows: [[PuzzleCell]]) -> some View {
        let cols = rows.map(\.count).max() ?? 1
        let gap: CGFloat = b.style == .tiles ? side * 0.14 : 0
        return SquareGrid(cols: cols, side: side, gap: gap) {
            ForEach(0..<rows.count * cols, id: \.self) { i in
                let (r, c) = (i / cols, i % cols)
                if c < rows[r].count {
                    cell(b, rows[r][c], r, c, index: i, cols: cols)
                } else {
                    Color.clear
                }
            }
        }
        .accessibilityElement(children: marks != nil && b.input != nil ? .contain : .combine)
    }

    @ViewBuilder
    private func cell(_ b: PuzzleBlock, _ cell: PuzzleCell, _ r: Int, _ c: Int, index: Int, cols: Int) -> some View {
        let mark = marks?.wrappedValue[index]
        let face = PuzzleCellView(cell: cell, block: b, row: r, col: c, cols: cols, rows: b.rows?.count ?? 1, side: side,
                                  entry: b.input ?? 0 > 0 ? mark : nil, colored: b.input == 0 && mark != nil, selected: b.input != nil && selected == index)
        if let n = b.input, let marks, n == 0 || cell.text == nil {
            Button {
                if n > 0 { selected = selected == index ? nil : index } else { marks.wrappedValue[index] = mark == nil ? 1 : nil }
            } label: { face.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel("\(r + 1)行 \(c + 1)列 \(cell.mark ?? "") \(cell.text ?? mark.map(String.init) ?? "空き")")
                .accessibilityAddTraits(selected == index || (n == 0 && mark != nil) ? .isSelected : [])
        } else {
            face
        }
    }

    /// 数字を選ぶ所
    private func pad(_ n: Int, _ marks: Binding<[Int: Int]>) -> some View {
        VStack(spacing: 6) {
            Text(selected == nil ? "空いた ますを タップしてね" : "入れる数字は？").font(.caption)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                ForEach(1...n, id: \.self) { v in
                    key(String(v), "\(v)を入れる") { if let selected { marks.wrappedValue[selected] = v } }
                }
                key("消", "このますを消す") { if let selected { marks.wrappedValue[selected] = nil } }
            }
            .disabled(selected == nil)
            .opacity(selected == nil ? 0.45 : 1)
        }
    }

    private func key(_ text: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.title3.bold())
                // 紙ごと縮めて出しても、指で押せる大きさが残るようにする
                .frame(maxWidth: .infinity, minHeight: PlayStyle.minTap * max(1, side / 52))
                .background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(MapPaper.ink.opacity(0.5)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// 真四角のますを並べる。大きさを幅だけから決めるので、一覧（List）の中でも高さがぶれない
struct SquareGrid: Layout {
    var cols: Int
    var side: CGFloat
    var gap: CGFloat = 0

    private func cellSide(_ width: CGFloat?) -> CGFloat {
        guard let width, width.isFinite else { return side }
        return max(0, min(side, (width - gap * CGFloat(cols - 1)) / CGFloat(cols)))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let s = cellSide(proposal.width), rows = (subviews.count + cols - 1) / cols
        return CGSize(width: s * CGFloat(cols) + gap * CGFloat(cols - 1), height: s * CGFloat(rows) + gap * CGFloat(max(0, rows - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let s = cellSide(bounds.width + 0.01)
        for (i, v) in subviews.enumerated() {
            v.place(at: CGPoint(x: bounds.minX + CGFloat(i % cols) * (s + gap), y: bounds.minY + CGFloat(i / cols) * (s + gap)),
                    proposal: ProposedViewSize(width: s, height: s))
        }
    }
}

private struct PuzzleCellView: View {
    var cell: PuzzleCell
    var block: PuzzleBlock
    var row: Int
    var col: Int
    var cols: Int
    var rows: Int
    var side: CGFloat
    var entry: Int?
    var colored: Bool
    var selected: Bool

    var body: some View {
        fill
            .overlay {
                if let t = cell.text {
                    Text(t).font(.custom("HiraMaruProN-W4", size: side * 0.5).bold()).lineLimit(1).minimumScaleFactor(0.3).padding(side * 0.05)
                } else if let entry {
                    Text(String(entry)).font(.custom("HiraMaruProN-W4", size: side * 0.5)).minimumScaleFactor(0.3)
                        .lineLimit(1).foregroundStyle(PlayStyle.blue).padding(side * 0.05)
                }
            }
            .overlay(alignment: cell.text == nil && entry == nil && cell.edges != nil ? .center : .topLeading) {
                if let m = cell.mark {
                    Text(m).font(.system(size: max(9, side * 0.24), weight: .bold)).foregroundStyle(MapPaper.red).padding(1)
                }
            }
            .overlay { lines }
    }

    private var fill: Color {
        if selected { return PlayStyle.blue.opacity(0.25) }
        if colored { return PlayStyle.gold.opacity(0.55) }
        if cell.tint == true { return PlayStyle.gold.opacity(0.6) }
        return block.style == .plain || (block.style == .tiles && cell.edges == nil) ? .clear : .white.opacity(0.55)
    }

    private var lines: some View {
        Canvas { ctx, size in
            func line(_ edge: Character, _ width: CGFloat) {
                var p = Path()
                switch edge {
                case "t": p.move(to: .zero); p.addLine(to: CGPoint(x: size.width, y: 0))
                case "b": p.move(to: CGPoint(x: 0, y: size.height)); p.addLine(to: CGPoint(x: size.width, y: size.height))
                case "l": p.move(to: .zero); p.addLine(to: CGPoint(x: 0, y: size.height))
                default: p.move(to: CGPoint(x: size.width, y: 0)); p.addLine(to: CGPoint(x: size.width, y: size.height))
                }
                ctx.stroke(p, with: .color(MapPaper.ink), style: StrokeStyle(lineWidth: width, lineCap: .square))
            }
            if block.style == .table {
                for e in "trbl" { line(e, 1) }
                let (br, bc) = (block.boxRows ?? rows, block.boxCols ?? cols)
                if row % br == 0 { line("t", 3) }
                if col % bc == 0 { line("l", 3) }
                if row == rows - 1 { line("b", 3) }
                if col == cols - 1 { line("r", 3) }
            }
            for e in cell.edges ?? "" { line(e, 4) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
