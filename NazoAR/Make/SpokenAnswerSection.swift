import NazoCore
import SwiftUI

/// 答え方の欄：拡声器で叫んで答えるか。小問・ターンの答え・大謎で同じ
struct SpokenAnswerSection: View {
    var model: EditorModel
    var answerID: String

    var body: some View {
        let on = model.course.isSpoken(answerID)
        Section {
            Toggle(isOn: Binding(get: { on }, set: { v in model.update { $0.setSpoken(v, for: answerID) } })) {
                Label("拡声器で 叫んで答える", systemImage: "megaphone.fill")
            }
        } footer: {
            if !on {
                Text("ふつうはオフのままでOK。オンにすると、文字を打つ代わりに、声で答える謎になります。")
            } else {
                Text("遊ぶ人は、持ち物の拡声器を自分で使って、正解の言葉を叫びます。画面では拡声器のことを教えないので、問題の文に「〇〇を言え」「大きな声で伝えろ」のように書いておこう。")
            }
        }
    }
}
