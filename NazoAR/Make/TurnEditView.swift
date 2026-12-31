import NazoCore
import SwiftUI

/// 作る画面 B：ターンの中身。小問カードの一覧、つなぎ方の選択、計算結果 ✓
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
    @State private var deleting: Question?

    var body: some View {
        Form {
            Section {
                TextField("名前", text: $turn.title)
            } header: {
                Text("ターン \((model.course.turns.firstIndex { $0.id == turn.id } ?? 0) + 1) / \(model.course.turns.count)")
            } footer: {
                Text("手順：① 小問を考えて置く → ② 下の「つなぎ方」で答えから文字を取り出す → ③ ターンの答えにする")
            }
            Section {
                // 1 問を 1 行にする。1 行に何枚も並べると、どれを押しても全部のリンクが動き、ちがう小問が開いてしまう
                ForEach(turn.questions, id: \.id) { q in
                    NavigationLink(value: EditRoute.question(q.id)) { questionRow(q) }
                        .swipeToDelete { deleting = q }
                }
                HStack {
                    Button("＋ ことばが答えの小問") { model.addQuestion(to: turn.id, kind: .solve) }
                    Spacer()
                    Button("＋ 数字が答えの小問") {
                        if let id = model.addQuestion(to: turn.id, kind: .solve) { model.setAnswerKind(.number, for: id) }
                    }
                }
                .buttonStyle(TextButtonStyle())
            } header: {
                Text("小問カード")
            } footer: {
                Text("左にスワイプで消せます。")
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
                            .foregroundStyle(PlayStyle.goldText)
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

            TurnSheetSection(model: model, turnID: turn.id)

            Section("ターンの答え") {
                TextField("答え（、で区切ると別の書き方も）", text: Binding(
                    get: { turn.answers.joined(separator: "、") },
                    set: { turn.answers = EditorModel.split($0) }
                ))
                Button("つないだ結果を答えにする") {
                    if let j = try? Answers.joined(turn) { turn.answers = [j] + turn.answers.dropFirst().filter { $0 != j } }
                }
            }

            SpokenAnswerSection(model: model, answerID: turn.id)

            Section("解けたとき") {
                ActionListEditor(actions: $turn.onSolved, course: model.course, editing: $actionEditing)
            }
        }
        .partEditorSheet($actionEditing, course: model.course)
        .navigationTitle(turn.title)
        .alert("「\(deleting?.title ?? "")」を消しますか？",
               isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { q in
            Button("消す", role: .destructive) { withAnimation { model.deleteQuestion(q.id) } }
            Button("やめる", role: .cancel) {}
        } message: { _ in
            Text("問題・正解・ヒントも消えて、元に戻せません。")
        }
    }

    private func questionRow(_ q: Question) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(q.title).font(.headline)
                Text(q.effectiveAnswerKind == .number ? "数字が答え" : "ことばが答え")
                    .font(.caption2.bold())
                    .foregroundStyle(q.effectiveAnswerKind == .number ? .black : .white)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(q.effectiveAnswerKind == .number ? PlayStyle.gold : PlayStyle.blue, in: Capsule())
            }
            Text("答え：\(q.answers.first ?? "まだ")　📍 \(q.place.flatMap { model.course.place($0)?.label } ?? "置き場所なし")")
                .font(.footnote).foregroundStyle(.secondary)
            if let r = model.course.reveal(of: q.id) {
                Label(r.style.label, systemImage: r.style.icon).font(.footnote).foregroundStyle(PlayStyle.goldText)
            }
            FlowLayout(spacing: 4) {
                StatusChip(text: "考えた", on: CreationGuide.isThought(q))
                StatusChip(text: "置いた", on: CreationGuide.isPlaced(q.place, course: model.course, ar: ar))
            }
        }
        .padding(.vertical, 2)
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
    @State private var confirmDelete = false
    @Environment(ARController.self) private var ar
    @Environment(\.replaceRoute) private var replaceRoute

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
                    // 次の謎は、今の画面と入れ替えて開く（積み重ねると「戻る」で前の謎に戻ってしまい、順番がおかしく感じるため）
                    if let next = CreationGuide.nextQuestion(after: questionID, in: model.course) {
                        nextLink(.question(next.id), "次の謎へ：\(CreationGuide.location(of: next.id, in: model.course))")
                    } else {
                        nextLink(.finale, "次へ：大謎を考える")
                    }
                    if let t = model.course.turn(containing: questionID) {
                        NavigationLink(value: EditRoute.turn(t.id)) {
                            Label("\(t.title)の答えをつなぐ", systemImage: "link")
                        }
                    }
                }
                Section {
                    Button("この小問を消す", role: .destructive) { confirmDelete = true }
                }
            }
            .puzzleSheets()
            .navigationTitle(q.wrappedValue.title)
            .alert("「\(q.wrappedValue.title)」を消しますか？", isPresented: $confirmDelete) {
                Button("消す", role: .destructive) {
                    dismiss()
                    model.deleteQuestion(questionID)
                }
                Button("やめる", role: .cancel) {}
            } message: {
                Text("問題・正解・ヒントも消えて、元に戻せません。")
            }
        } else {
            ContentUnavailableView("この小問はありません", systemImage: "questionmark")
        }
    }

    @ViewBuilder
    private func nextLink(_ route: EditRoute, _ title: String) -> some View {
        if let replaceRoute {
            Button { replaceRoute(route) } label: { Label(title, systemImage: "arrow.right").bold() }
        } else {
            NavigationLink(value: route) { Label(title, systemImage: "arrow.right").bold() }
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
            TrailSection(model: model)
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
        .puzzleSheets()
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

    /// 出し方・メモ・時間などの工夫（なくてもよい）を開いているか
    @State private var showMore = false

    private var answerKind: AnswerKind {
        (questionID == model.course.finale.id ? model.course.finale.answerKind : model.course.question(questionID)?.answerKind) ?? .word
    }

    var body: some View {
        let answerKind = answerKind
        Section {
            TextField("問題の文", text: $prompt.text, axis: .vertical)
                .lineLimit(2...6)
            TextField("絵文字（なくてもOK）", text: Binding(get: { prompt.emoji ?? "" }, set: { prompt.emoji = $0.isEmpty ? nil : $0 }))
        } header: {
            Text("① 問題")
        }
        PuzzleSection(turn: model.course.turn(containing: questionID), questionID: questionID, prompt: $prompt, answers: $answers, hints: $hints,
                      answerKind: answerKind, requiredLetter: model.course.requiredLetter(for: questionID)) { model.setAnswerKind($0, for: questionID) }
        Section {
            if let ch = model.course.requiredLetter(for: questionID) {
                Label("ことば（キーワードの「\(String(ch))」を入れる小問なので、数字にはできません）", systemImage: "lock.fill")
                    .font(.subheadline)
            } else {
                Picker("答えの種類", selection: Binding(get: { answerKind }, set: { model.setAnswerKind($0, for: questionID) })) {
                    Text("ことば").tag(AnswerKind.word)
                    Text("数字").tag(AnswerKind.number)
                }
                .pickerStyle(.segmented)
            }
            TextField(answerKind == .number ? "正解の数字" : "正解（、で区切ると別の書き方も）", text: Binding(
                get: { answers.joined(separator: "、") }, set: { answers = EditorModel.split($0) }
            ))
            .keyboardType(answerKind == .number ? .numberPad : .default)
            if let first = answers.first {
                if answerKind == .number {
                    LabeledContent("数字", value: Answers.isNumber(first) ? "\(Answers.letters(of: first).count) けた" : "数字でない文字があります")
                } else {
                    LabeledContent("文字の数", value: "\(Answers.letters(of: first).count) 文字（\(Answers.isHiragana(first) ? "ひらがな" : "キーワードに使えない")）")
                }
            }
        } header: {
            Text("② 正解")
        } footer: {
            Text(answerKind == .number
                 ? "数字の答えは、キーワードには使いません。"
                 : "最初の書き方が正式な答え。カタカナ・全角・空白の違いは自動で同じとみなします。ひらがなの答えは、1 文字取り出してキーワードに使えます。")
        }
        SpokenAnswerSection(model: model, answerID: questionID)
        Section {
            TextField("ヒント（1 行に 1 つ）", text: Binding(
                get: { hints.joined(separator: "\n") },
                set: { hints = $0.split(separator: "\n").map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
            ), axis: .vertical)
            .lineLimit(2...5)
        } header: {
            Text("③ ヒント（なくてもOK）")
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
                    Label("この謎を部屋に置く（AR）", systemImage: "arkit").bold().foregroundStyle(PlayStyle.blueText)
                }
            } else {
                Button {
                    model.addPlace(forQuestion: questionID)
                } label: {
                    Label("この謎の置き場所を作る", systemImage: "mappin.and.ellipse")
                }
            }
        } header: {
            Text("④ 部屋のどこに置く？")
        } footer: {
            Text("置き場所を作ったら「この謎を部屋に置く」で、実際の部屋に置こう。")
        }
        Section {
            Button {
                withAnimation { showMore.toggle() }
            } label: {
                Label(showMore ? "工夫をとじる" : "もっと工夫する（なくてもOK）", systemImage: showMore ? "chevron.up" : "sparkles")
            }
        } footer: {
            if !showMore { Text("出し方（見つめると出る・宝箱など）・時間で増える手がかり・手がかりのメモ・カードの名前") }
        }
        if showMore {
            RevealSection(model: model, questionID: questionID)
            TimedClueSection(model: model, questionID: questionID)
            MemoSection(model: model, questionID: questionID)
            Section("カードの名前") {
                TextField("名前（例 小問A）", text: $title)
            }
        }
    }
}
