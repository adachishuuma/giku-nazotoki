import NazoCore
import SwiftUI

/// ターンの問題用紙（遊ぶ画面）。解いた答えを自分でマスに書き、出てきた言葉をたよりにターンの答えを見つける。
/// 「こたえ」のページと、ターンの答えのカードで同じものを出す。
struct TurnSheetView: View {
    var vm: PlayViewModel
    var turn: Turn
    var sheet: AnswerSheet

    @State private var selected: String?
    @FocusState private var focused: Bool

    private var entries: [String: String] { vm.sheetEntries(turn.id) }
    private var current: String { selected ?? sheet.questions.first ?? "" }

    var body: some View {
        let texts = turn.sheetTexts
        VStack(alignment: .leading, spacing: 14) {
            TurnSheetPaper(above: texts.above, below: texts.below) {
                VStack(spacing: 12) {
                    AnswerGrid(sheet: sheet, turn: turn, entries: entries, selected: current, onSelect: select)
                    inputRow
                    if tooLong {
                        Text("マスに入りきらないよ。ひらがなで書いてね").font(.footnote.bold()).foregroundStyle(MapPaper.red)
                    }
                }
            }
            if vm.engine.isAvailable(turn.id, in: vm.state) {
                Text("\(turn.title)の答え").font(.headline)
                AnswerInput(vm: vm, id: turn.id)
            }
        }
        .onAppear { vm.markPaperSeen(turn.id) }
    }

    private var tooLong: Bool {
        guard let c = sheet.columns.first(where: { $0.question == current }) else { return false }
        return Answers.letters(of: entries[current] ?? "").count > c.length
    }

    private var inputRow: some View {
        HStack {
            TextField("", text: Binding(
                get: { entries[current] ?? "" },
                set: { vm.setSheetEntry($0, turn: turn.id, question: current) }
            ), prompt: Text("\(title(current))の答えを書く").foregroundStyle(MapPaper.ink.opacity(0.6)))
            .font(.headline)
            .padding(.horizontal, 12)
            .frame(minHeight: PlayStyle.minTap)
            .background(.white, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MapPaper.ink.opacity(0.6), lineWidth: 1.5))
            .autocorrectionDisabled()
            .focused($focused)
            .submitLabel(next == nil ? .done : .next)
            .onSubmit { if let next { select(next) } }
            if let next {
                Button("次の列") { select(next) }
                    .buttonStyle(TextButtonStyle(color: MapPaper.ink))
            }
        }
    }

    private var next: String? {
        guard let i = sheet.questions.firstIndex(of: current), i + 1 < sheet.questions.count else { return nil }
        return sheet.questions[i + 1]
    }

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

/// 答えを入れる所。叫んで答える謎では、入れる欄を出さない（持ち物の拡声器を自分で使ってもらう）
struct AnswerInput: View {
    var vm: PlayViewModel
    var id: String
    @State private var text = ""
    @State private var shake: CGFloat = 0
    @State private var wrong = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if vm.course.isSpoken(id) {
                // 拡声器を使うことは言わない（遊ぶ人に ひらめいてほしい。人の判断）
                Text("この紙には、答えを書く所が ないみたい… どうやって 伝えよう？")
                    .font(.subheadline.bold())
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            } else {
                HStack(spacing: 10) {
                    TextField("", text: $text, prompt: Text("答えを入れてね").foregroundStyle(MapPaper.ink.opacity(0.6)))
                        .font(.headline)
                        .kerning(2)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 48)
                        .background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MapPaper.ink.opacity(0.6), lineWidth: 1.5))
                        .submitLabel(.done)
                        .onSubmit(submit)
                        .modifier(ShakeEffect(amount: shake))
                        .modifier(DemoTyping(id: id, text: $text, submit: submit))
                    let empty = text.trimmingCharacters(in: .whitespaces).isEmpty
                    Button(action: submit) {
                        Text("答える").font(.headline).foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 48)
                            .background(MapPaper.red.opacity(empty ? 0.45 : 1), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(empty)
                }
                if wrong {
                    Label("ちがうみたい", systemImage: "xmark.circle.fill").font(.footnote.bold()).foregroundStyle(MapPaper.red)
                }
            }
        }
        .foregroundStyle(MapPaper.ink)
        .onChange(of: vm.wrongCount) {
            wrong = true
            withAnimation(.linear(duration: 0.4)) { shake += 1 }
        }
    }

    private func submit() {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        wrong = false
        vm.answer(id, text: text)
    }
}
