import NazoCore
import SwiftUI

/// 謎に付ける「部屋に置くメモ」の欄。
/// メモは部屋に置かれ、遊ぶ人がタップすると拾えて、持ち物でいつでも読める（NazoCore の Memo）。
/// どの道具を使うか・どこを見るかの手がかりに使う（例：「小問A　黒き光を当てると…」）。
struct MemoSection: View {
    var model: EditorModel
    var questionID: String
    /// 手順の画面では、説明を短くする
    var simple = false

    var body: some View {
        let course = model.course
        let memos = course.memos(of: questionID)
        Section {
            ForEach(memos, id: \.id) { m in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top) {
                        Text("📝")
                        TextField("メモに書くこと", text: Binding(
                            get: { model.course.item(m.id)?.text ?? "" },
                            set: { v in model.update { $0.setMemoText(m.id, v) } }
                        ), axis: .vertical)
                        .lineLimit(1...4)
                        Button(role: .destructive) {
                            model.update { $0.removeMemo(m.id) }
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("このメモを消す")
                    }
                    if !simple, let place = m.place {
                        NavigationLink(value: EditRoute.placement(place)) {
                            Label("このメモを部屋に置く（AR）", systemImage: "arkit")
                        }
                    }
                }
            }
            Button {
                let text = course.memoExample(for: questionID)
                let place = model.addPlace(label: "\(course.question(questionID)?.title ?? "謎")のメモの場所")
                model.update { $0.addMemo(to: questionID, text: text, place: place) }
            } label: {
                Label(memos.isEmpty ? "手がかりのメモを部屋に置く" : "メモをもう 1 枚置く", systemImage: "note.text.badge.plus")
            }
        } header: {
            Text("手がかりのメモ")
        } footer: {
            Text(simple
                 ? "例：「\(course.question(questionID)?.title ?? "小問A")　黒き光を当てると…」。遊ぶ人は拾って、持ち物で読めます。置く場所は、このあと決めます。"
                 : "メモは部屋に置かれ、遊ぶ人がタップすると拾えて、持ち物でいつでも読めます。どの道具を使うか・どこを見るかの手がかりにしよう。")
        }
    }
}
