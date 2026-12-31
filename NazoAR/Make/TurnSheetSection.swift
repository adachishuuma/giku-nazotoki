import NazoCore
import SwiftUI

/// ターンの問題用紙を作る欄。マスは小問の答えから自動で作り、作る人は上と下の文を書く
struct TurnSheetSection: View {
    var model: EditorModel
    var turnID: String

    var body: some View {
        if let turn = model.course.turn(turnID) {
            let texts = turn.sheetTexts
            // 先にできあがりを見せてから、書く欄を出す（何を作っているのか分かるように）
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
                Text("遊ぶ人に見える紙（見本）")
            } footer: {
                Text("見本には答えを入れてあります。遊ぶ人には、マスは空で出ます。")
            }
            Section {
                ExampleText(text: "上「小問の場所を」＋キーワード「つなげろ」＋下「現れた形を答えよ」→ 続けて読むと「小問の場所を つなげろ。現れた形を答えよ」")
                field("マスの上に書く文", turn.prompt) { $0.prompt = $1 }
                field("マスの下に書く文", turn.promptBelow) { $0.promptBelow = $1 }
            } header: {
                Text("紙に書く文")
            } footer: {
                Text(turn.clue.map { "マスをうめると「\($0)」が出てきます。上の文・キーワード・下の文を続けて読むと、次にやることが分かるように書こう。" }
                     ?? "マスをうめると、印の行に言葉が出てきます。")
                    + Text("どちらも空なら、決まった文が出ます。")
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
