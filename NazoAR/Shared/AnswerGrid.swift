import NazoCore
import SwiftUI

/// ターンの問題用紙のマス（クロスワード）。小問の答えを 1 列ずつ縦に書くと、矢印の行に言葉が出てくる。
/// 遊ぶ画面と、作る画面の見本の両方で使う。
struct AnswerGrid: View {
    var sheet: AnswerSheet
    var turn: Turn
    /// 小問の ID → 書いた文字
    var entries: [String: String]
    /// 選んでいる列の小問
    var selected: String?
    /// 列をタップした（nil なら見るだけ）
    var onSelect: ((String) -> Void)?

    private let cell: CGFloat = 42
    private let headerHeight: CGFloat = 40

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "arrowshape.right.fill")
                .font(.system(size: 22))
                .foregroundStyle(MapPaper.red)
                .frame(width: 26, height: cell)
                .padding(.top, headerHeight + CGFloat(sheet.arrowRow) * cell)
                .accessibilityHidden(true)
            // 列が多いときだけ横に動かす。少なければ真ん中に置く
            ViewThatFits(in: .horizontal) {
                columns
                ScrollView(.horizontal, showsIndicators: false) { columns }
            }
        }
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var columns: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(Array(sheet.columns.enumerated()), id: \.offset) { _, c in
                if let onSelect {
                    Button { onSelect(c.question) } label: { column(c) }.buttonStyle(.plain)
                } else {
                    column(c)
                }
            }
        }
        .padding(2)
    }

    private func column(_ c: AnswerSheet.Column) -> some View {
        let letters = sheet.letters(in: c, entries: entries)
        let active = c.question == selected
        let title = turn.questions.first { $0.id == c.question }?.title ?? ""
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                Text("\(c.number)").font(.system(size: 14, weight: .bold))
                    .frame(width: 22, height: 22)
                    .overlay(Circle().stroke(lineWidth: 1.5))
                Text(title).font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: cell, height: headerHeight, alignment: .top)
            .foregroundStyle(active ? MapPaper.red : MapPaper.ink)
            VStack(spacing: 0) {
                ForEach(0..<c.length, id: \.self) { i in
                    Text(i < letters.count ? String(letters[i]) : "")
                        .font(.system(size: 22, weight: .bold))
                        .rotationEffect(.degrees(i < letters.count && letters[i] == "ー" ? 90 : 0))  // 縦書きの長音
                        .foregroundStyle(.black)
                        .frame(width: cell, height: cell)
                        .background(i == c.pick ? PlayStyle.glow : .white)
                        .border(active ? MapPaper.red : .black, width: active ? 2 : 1)
                }
            }
            .padding(.top, CGFloat(c.offset) * cell)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(c.number)番 \(title)、\(c.length)マス")
        .accessibilityValue(letters.isEmpty ? "空" : String(letters))
    }
}

/// 問題用紙：上の文・マス・下の文
struct TurnSheetPaper<Grid: View>: View {
    var above: String
    var below: String
    @ViewBuilder var grid: Grid

    var body: some View {
        VStack(spacing: 18) {
            text(above)
            grid
            text(below)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .foregroundStyle(MapPaper.ink)
        .background { MapFrame() }
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder
    private func text(_ s: String) -> some View {
        if !s.isEmpty {
            Text(s).font(MapPaper.font(.title3)).lineSpacing(6).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
