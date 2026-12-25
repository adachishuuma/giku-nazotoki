import NazoCore
import SwiftUI

/// 作る画面 B：ターンの中身。小問カードの格子、つなぎ方の選択、計算結果 ✓
struct TurnEditView: View {
    var model: EditorModel
    var turnID: String

    var body: some View {
        if let turn = model.turn(turnID) {
            TurnForm(model: model, turn: turn)
        } else {
            ContentUnavailableView("このターンはありません", systemImage: "questionmark")
        }
    }
}

private struct TurnForm: View {
    var model: EditorModel
    @Binding var turn: Turn
    @Environment(ARController.self) private var ar
    @State private var actionEditing: PartEditing?

    var body: some View {
        Form {
            Section {
                TextField("名前", text: $turn.title)
            } header: {
                Text("ターン \((model.course.turns.firstIndex { $0.id == turn.id } ?? 0) + 1) / \(model.course.turns.count)")
            } footer: {
                Text("手順：① 小問を考えて置く → ② 下の「つなぎ方」で答えから文字を取り出す → ③ ターンの答えにする")
            }
            Section("小問カード") {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(turn.questions, id: \.id) { q in
                        NavigationLink(value: EditRoute.question(q.id)) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(q.kind == .gimmick ? "仕掛け" : "解く謎")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(q.kind == .gimmick ? PlayStyle.gold : PlayStyle.blue, in: Capsule())
                                Text(q.title).bold().foregroundStyle(.primary)
                                Text(q.answers.first ?? "").font(PlayStyle.small).foregroundStyle(.secondary)
                                Text(q.place.flatMap { model.course.place($0)?.label } ?? "置き場所なし")
                                    .font(.system(size: 10)).foregroundStyle(.secondary)
                                HStack(spacing: 3) {
                                    StatusChip(text: "考えた", on: CreationGuide.isThought(q))
                                    StatusChip(text: "置いた", on: CreationGuide.isPlaced(q.place, course: model.course, ar: ar))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack {
                    Button("＋ 解く謎") { model.addQuestion(to: turn.id, kind: .solve) }
                    Spacer()
                    Button("＋ 仕掛けの小問") { model.addQuestion(to: turn.id, kind: .gimmick) }
                }
                .buttonStyle(.borderless)
            }

            Section {
                ForEach(turn.join.picks.indices, id: \.self) { i in
                    HStack {
                        Picker("", selection: $turn.join.picks[i].question) {
                            ForEach(turn.questions, id: \.id) { Text($0.title).tag($0.id) }
                        }
                        .labelsHidden()
                        Stepper("\(turn.join.picks[i].index) 文字目", value: $turn.join.picks[i].index, in: 1...20)
                        Text(letter(turn.join.picks[i]))
                            .font(.system(size: 20, weight: .bold))
                            .frame(width: 30)
                            .foregroundStyle(PlayStyle.gold)
                    }
                }
                .onDelete { turn.join.picks.remove(atOffsets: $0) }
                Button("＋ 文字を足す") {
                    if let q = turn.questions.first { turn.join.picks.append(JoinPick(question: q.id, index: 1)) }
                }
                HStack {
                    Text("つないだ結果")
                    Spacer()
                    let result = joined
                    Text(result.text).font(.system(size: 20, weight: .bold)).kerning(3)
                    Image(systemName: result.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(result.ok ? PlayStyle.green : PlayStyle.red)
                }
            } header: {
                Text("つなぎ方")
            } footer: {
                Text("文字の数はアプリが数えます。取り出しに使う答えはひらがなにしてね。")
            }

            Section("ターンの答え") {
                TextField("答え（、で区切ると別の書き方も）", text: Binding(
                    get: { turn.answers.joined(separator: "、") },
                    set: { turn.answers = EditorModel.split($0) }
                ))
                Button("つないだ結果を答えにする") {
                    if let j = try? Answers.joined(turn) { turn.answers = [j] + turn.answers.dropFirst().filter { $0 != j } }
                }
            }

            Section("解けたとき") {
                ActionListEditor(actions: $turn.onSolved, course: model.course, editing: $actionEditing)
            }
        }
        .partEditorSheet($actionEditing, course: model.course)
        .navigationTitle(turn.title)
    }

    private func letter(_ p: JoinPick) -> String {
        guard let q = turn.questions.first(where: { $0.id == p.question }) else { return "？" }
        do { return String(try Answers.pick(from: q, index: p.index)) } catch { return "✗" }
    }

    private var joined: (text: String, ok: Bool) {
        do {
            let j = try Answers.joined(turn)
            return (j, Answers.normalize(turn.answers.first ?? "") == j)
        } catch {
            return ("—", false)
        }
    }
}

/// 小問カードの中身
struct QuestionEditView: View {
    var model: EditorModel
    var questionID: String
    @Environment(\.dismiss) private var dismiss
    @Environment(ARController.self) private var ar

    var body: some View {
        if let q = model.question(questionID) {
            Form {
                Section {
                    QuestionProgressHeader(location: CreationGuide.location(of: questionID, in: model.course),
                                           question: q.wrappedValue,
                                           placed: CreationGuide.isPlaced(q.wrappedValue.place, course: model.course, ar: ar))
                }
                QuestionFields(model: model, questionID: questionID, title: q.title, kind: q.kind, prompt: q.prompt, answers: q.answers,
                               hints: q.hints, place: q.place, appearsWhen: q.appearsWhen, gimmick: q.gimmick)
                Section {
                    if let next = CreationGuide.nextQuestion(after: questionID, in: model.course) {
                        NavigationLink(value: EditRoute.question(next.id)) {
                            Label("次の謎へ：\(CreationGuide.location(of: next.id, in: model.course))", systemImage: "arrow.right")
                                .bold()
                        }
                    } else {
                        NavigationLink(value: EditRoute.finale) {
                            Label("次へ：大謎を考える", systemImage: "arrow.right").bold()
                        }
                    }
                    if let t = model.course.turn(containing: questionID) {
                        NavigationLink(value: EditRoute.turn(t.id)) {
                            Label("\(t.title)の答えをつなぐ", systemImage: "link")
                        }
                    }
                }
                Section {
                    Button("この小問を消す", role: .destructive) {
                        dismiss()
                        model.deleteQuestion(questionID)
                    }
                }
            }
            .navigationTitle(q.wrappedValue.title)
        } else {
            ContentUnavailableView("この小問はありません", systemImage: "questionmark")
        }
    }
}

/// 大謎（小問と同じ項目＋伏線＋解けたとき）
struct FinaleEditView: View {
    var model: EditorModel
    @Environment(ARController.self) private var ar
    @State private var actionEditing: PartEditing?

    var body: some View {
        let f = model.finale
        Form {
            Section {
                QuestionProgressHeader(location: "大謎（最後の謎）", question: f.wrappedValue.asQuestion,
                                       placed: CreationGuide.isPlaced(f.wrappedValue.place, course: model.course, ar: ar))
            }
            QuestionFields(model: model, questionID: model.course.finale.id, title: f.title, kind: f.kind, prompt: f.prompt, answers: f.answers,
                           hints: f.hints, place: f.place, appearsWhen: f.appearsWhen, gimmick: f.gimmick)
            Section {
                ForEach(useCandidates, id: \.id) { c in
                    Toggle(c.label, isOn: Binding(
                        get: { f.wrappedValue.uses.contains(c.id) },
                        set: { on in
                            if on { f.wrappedValue.uses.append(c.id) } else { f.wrappedValue.uses.removeAll { $0 == c.id } }
                        }
                    ))
                }
            } header: {
                Text("伏線として使うもの")
            } footer: {
                Text("置き場所が空なら、仕掛けの「謎カードを開く」で開くまで出ません。")
            }
            Section("解けたとき") {
                ActionListEditor(actions: f.onSolved, course: model.course, editing: $actionEditing)
            }
        }
        .partEditorSheet($actionEditing, course: model.course)
        .navigationTitle("大謎")
    }

    private var useCandidates: [(id: String, label: String)] {
        model.course.places.map { ($0.id, "📍 \($0.label)") }
            + model.course.turns.flatMap { $0.questions.map { ($0.id, "🃏 \($0.title)") } }
            + model.course.items.map { ($0.id, "\($0.icon) \($0.name)") }
    }
}

/// 小問と大謎で共通の入力欄
private struct QuestionFields: View {
    var model: EditorModel
    var questionID: String
    @Binding var title: String
    @Binding var kind: QuestionKind
    @Binding var prompt: Prompt
    @Binding var answers: [String]
    @Binding var hints: [String]
    @Binding var place: String?
    @Binding var appearsWhen: String?
    @Binding var gimmick: String?

    var body: some View {
        Section("カード") {
            TextField("名前（例 小問A）", text: $title)
            Picker("種類", selection: $kind) {
                Text("解く謎").tag(QuestionKind.solve)
                Text("仕掛け").tag(QuestionKind.gimmick)
            }
            .pickerStyle(.segmented)
        }
        Section("問題") {
            TextField("問題の文", text: $prompt.text, axis: .vertical).lineLimit(2...6)
            TextField("絵文字（任意）", text: Binding(get: { prompt.emoji ?? "" }, set: { prompt.emoji = $0.isEmpty ? nil : $0 }))
        }
        Section {
            TextField("正解（、で区切ると別の書き方も）", text: Binding(
                get: { answers.joined(separator: "、") }, set: { answers = EditorModel.split($0) }
            ))
            if let first = answers.first {
                LabeledContent("文字の数", value: "\(Answers.letters(of: first).count) 文字（\(Answers.isHiragana(first) ? "ひらがな" : "取り出しに使えない")）")
            }
        } header: {
            Text("正解")
        } footer: {
            Text("最初の書き方が正式な答え。カタカナ・全角・空白の違いは自動で同じとみなします。")
        }
        Section {
            TextField("ヒント（1 行に 1 つ）", text: Binding(
                get: { hints.joined(separator: "\n") },
                set: { hints = $0.split(separator: "\n").map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
            ), axis: .vertical)
            .lineLimit(2...5)
        } header: {
            Text("ヒント")
        } footer: {
            Text("1 つ目は方向だけ、2 つ目はほぼ答え。")
        }
        Section {
            Picker("置き場所", selection: $place) {
                Text("なし（手元のメモ）").tag(String?.none)
                ForEach(model.course.places, id: \.id) { Text($0.label).tag(Optional($0.id)) }
            }
            if let place {
                NavigationLink(value: EditRoute.placement(place)) {
                    Label("この謎を部屋に置く（AR）", systemImage: "arkit").bold().foregroundStyle(PlayStyle.blue)
                }
            } else {
                Button {
                    model.addPlace(forQuestion: questionID)
                } label: {
                    Label("この謎の置き場所を作る", systemImage: "mappin.and.ellipse")
                }
            }
        } header: {
            Text("部屋のどこに置く？")
        } footer: {
            Text("置き場所を作ったら「この謎を部屋に置く」で、実際の部屋に置こう。")
        }
        Section("出し方") {
            Picker("出る条件の旗", selection: $appearsWhen) {
                Text("最初から").tag(String?.none)
                ForEach(model.course.flags, id: \.self) { Text($0).tag(Optional($0)) }
            }
            if kind == .gimmick {
                Picker("答えを出す仕掛け", selection: $gimmick) {
                    Text("なし").tag(String?.none)
                    ForEach(model.course.gimmicks, id: \.id) { Text($0.title).tag(Optional($0.id)) }
                }
            }
        }
    }
}
