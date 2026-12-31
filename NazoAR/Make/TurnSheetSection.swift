import NazoCore
import SwiftUI

/// ターンの問題用紙を作る欄。マスは小問の答えから自動で作り、作る人は上と下の文を書く
struct TurnSheetSection: View {
    var model: EditorModel
    var turnID: String

    var body: some View {
        if let turn = model.course.turn(turnID) {
            let texts = turn.sheetTexts
            Section {
                field("マスの上に書く文（例：小問の場所を）", turn.prompt) { $0.prompt = $1 }
                field("マスの下に書く文（例：現れた一文字を言え）", turn.promptBelow) { $0.promptBelow = $1 }
            } header: {
                Text("問題用紙に書く文（なくてもよい）")
            } footer: {
                Text(turn.clue.map { "問題用紙は、遊ぶ人が小問の答えを書きこむ紙です。マスをうめると「\($0)」が読めます。上の文 → \($0) → 下の文 と続けて読んで、次にやることが分かるように書こう。" }
                     ?? "問題用紙は、遊ぶ人が小問の答えを書きこむ紙です。マスをうめると、矢印の行に言葉が出てきます。")
                    + Text("どちらも空なら、決まった文が出ます。")
            }
            Section {
                if let sheet = AnswerSheet(turn: turn) {
                    TurnSheetPaper(above: texts.above, below: texts.below) {
                        AnswerGrid(sheet: sheet, turn: turn,
                                   entries: Dictionary(turn.questions.map { ($0.id, $0.answers.first ?? "") }, uniquingKeysWith: { a, _ in a }))
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(MapPaper.base)
                } else {
                    Label("小問の答えが全部そろうと、ここにマスができます", systemImage: "square.grid.3x3")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("遊ぶ人に出る 問題用紙（自動でできる）")
            } footer: {
                Text("見本には答えを入れてあります。遊ぶ人には、マスは空で出ます。")
            }
        }
    }

    private func field(_ title: String, _ value: String?, _ set: @escaping (inout Turn, String?) -> Void) -> some View {
        TextField(title, text: Binding(
            get: { value ?? "" },
            set: { v in
                model.update { c in
                    guard let i = c.turns.firstIndex(where: { $0.id == turnID }) else { return }
                    set(&c.turns[i], v.isEmpty ? nil : v)
                }
            }
        ), axis: .vertical)
        .lineLimit(1...5)
    }
}
