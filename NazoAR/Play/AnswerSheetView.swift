import NazoCore
import SwiftUI

/// ターンの答えの解答用紙（画面4）。列を選んで小問の答えを書きこみ、矢印の行を横に読む。
struct AnswerSheetView: View {
    @Bindable var vm: PlayViewModel
    var turn: Turn
    var sheet: AnswerSheet
    /// 矢印の行の文字を答えとして送る
    var onSubmit: (String) -> Void

    @State private var selected: String?
    @FocusState private var focused: Bool

    private let cell: CGFloat = 44
    private let headerHeight: CGFloat = 40

    private var entries: [String: String] { vm.sheetEntries[turn.id] ?? [:] }
    private var current: String { selected ?? sheet.questions.first ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            grid
            inputRow
            if tooLong {
                Text("マスに入りきらないよ。ひらがなで書いてね").font(PlayStyle.small).foregroundStyle(PlayStyle.redText)
            }
            Button("答える") { if let row { onSubmit(row) } }
                .buttonStyle(PrimaryButtonStyle(color: row == nil ? .gray : PlayStyle.blue))
                .disabled(row == nil)
        }
    }

    private var row: String? { sheet.row(entries: entries) }

    private var tooLong: Bool {
        guard let c = sheet.columns.first(where: { $0.question == current }) else { return false }
        return Answers.letters(of: entries[current] ?? "").count > c.length
    }

    // MARK: マス

    private var grid: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "arrowshape.right.fill")
                .font(.system(size: 24))
                .frame(width: 30, height: cell)
                .padding(.top, headerHeight + CGFloat(sheet.arrowRow) * cell)
                .accessibilityHidden(true)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 6) {
                    ForEach(Array(sheet.columns.enumerated()), id: \.offset) { _, c in
                        column(c)
                    }
                }
                .padding(2)
            }
        }
    }

    private func column(_ c: AnswerSheet.Column) -> some View {
        let letters = sheet.letters(in: c, entries: entries)
        let active = c.question == current
        return Button { select(c.question) } label: {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    Text("\(c.number)").font(.system(size: 14, weight: .bold))
                        .frame(width: 22, height: 22)
                        .overlay(Circle().stroke(lineWidth: 1.5))
                    Text(title(c.question)).font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(width: cell, height: headerHeight, alignment: .top)
                .foregroundStyle(active ? PlayStyle.blueText : .primary)
                VStack(spacing: 0) {
                    ForEach(0..<c.length, id: \.self) { i in
                        Text(i < letters.count ? String(letters[i]) : "")
                            .font(.system(size: 22, weight: .bold))
                            .rotationEffect(.degrees(i < letters.count && letters[i] == "ー" ? 90 : 0)) // 縦書きの長音
                            .foregroundStyle(.black)
                            .frame(width: cell, height: cell)
                            .background(i == c.pick ? PlayStyle.glow : .white)
                            .border(active ? PlayStyle.blue : .black, width: active ? 2 : 1)
                    }
                }
                .padding(.top, CGFloat(c.offset) * cell)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(c.number)番 \(title(c.question))、\(c.length)マス")
        .accessibilityValue(letters.isEmpty ? "空" : String(letters))
    }

    // MARK: 入力

    private var inputRow: some View {
        HStack {
            TextField("\(title(current))の答え", text: Binding(
                get: { entries[current] ?? "" },
                set: { vm.sheetEntries[turn.id, default: [:]][current] = $0 }
            ))
            .font(.system(size: 17, weight: .bold))
            .textFieldStyle(.roundedBorder)
            .autocorrectionDisabled()
            .focused($focused)
            .submitLabel(isLast ? .done : .next)
            .onSubmit { if let next { select(next) } }
            if let next {
                Button("次の列 →") { select(next) }
                    .buttonStyle(.bordered)
                    .frame(minHeight: PlayStyle.minTap)
            }
        }
    }

    private var next: String? {
        guard let i = sheet.questions.firstIndex(of: current), i + 1 < sheet.questions.count else { return nil }
        return sheet.questions[i + 1]
    }

    private var isLast: Bool { next == nil }

    /// 変換中の文字が別の列に入らないよう、いったんキーボードを閉じて確定させてから列を移る
    private func select(_ question: String) {
        focused = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            selected = question
            focused = true
        }
    }

    private func title(_ question: String) -> String {
        turn.questions.first { $0.id == question }?.title ?? ""
    }
}
