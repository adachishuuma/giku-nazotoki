import NazoCore
import SwiftUI

/// ターンの問題用紙の見本。マスは小問の答えから自動で作る（紙に書く文の欄はなくした。前に書いた文があれば、そのまま出る）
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
        }
    }
}
