import NazoCore
import SwiftUI

/// 作る手順の 1 ページ
enum WizardPage: Hashable {
    case info
    case question(String)
    case place(String)
    case join(String)
    case finale
    case finalePlace
    case map
    case check
}

/// 作る手順の画面。1 ページずつ進み、そのページのこと（問題を考える・部屋に置く…）が終わるまで「次へ」を押せない。
/// 最後まで終えると、全体の作る画面（CourseEditorView）に切り替わる。
struct CreationWizardView: View {
    var model: EditorModel
    @Environment(CourseStore.self) private var store
    @Environment(ARController.self) private var ar
    @State private var current: WizardPage?

    var body: some View {
        let pages = Self.pages(model.course)
        let page = current.flatMap { pages.contains($0) ? $0 : nil } ?? firstUndone(pages)
        let index = pages.firstIndex(of: page) ?? 0
        let done = isDone(page)
        VStack(spacing: 0) {
            header(page: page, index: index, total: pages.count)
            content(page)
                .frame(maxHeight: .infinity)
            bottomBar(pages: pages, index: index, done: done, page: page)
        }
        .navigationTitle(model.course.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if current == nil { current = firstUndone(pages) } }
        .onChange(of: page) { ensurePlace(for: page) }
        .onAppear { ensurePlace(for: page) }
    }

    // MARK: ページの並び

    static func pages(_ c: Course) -> [WizardPage] {
        var list: [WizardPage] = [.info]
        for t in c.turns {
            for q in t.questions { list += [.question(q.id), .place(q.id)] }
            list.append(.join(t.id))
        }
        list += [.finale, .finalePlace, .map, .check]
        return list
    }

    private func firstUndone(_ pages: [WizardPage]) -> WizardPage {
        pages.first { !isDone($0) } ?? .check
    }

    // MARK: 終わったか

    private func isDone(_ page: WizardPage) -> Bool {
        let c = model.course
        switch page {
        case .info:
            return !c.title.isEmpty && c.title != "新しいコース" && !c.story.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .question(let id):
            guard let q = c.question(id) else { return true }
            return CreationGuide.isThought(q) && hasNamedPlace(q.place)
        case .place(let id):
            return placed(c.question(id)?.place)
        case .join(let id):
            guard let t = c.turn(id) else { return true }
            return Answers.joinMatchesOfficial(t) && !(t.answers.first.map { ["こ", ""].contains($0) } ?? true)
        case .finale:
            return CreationGuide.isThought(c.finale.asQuestion) && hasNamedPlace(c.finale.place)
        case .finalePlace:
            return placed(c.finale.place)
        case .map:
            return !ar.isSupported || store.hasWorldMap(c.id)
        case .check:
            return Validator.validate(c).isPlayable
        }
    }

    private func hasNamedPlace(_ id: String?) -> Bool {
        guard let id, let p = model.course.place(id) else { return false }
        return !p.label.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// AR が使えない端末（シミュレーター）では、置き場所があれば置いたものとみなす
    private func placed(_ id: String?) -> Bool {
        guard let id else { return false }
        if !ar.isSupported { return true }
        return CreationGuide.isPlaced(id, course: model.course, ar: ar)
    }

    private func reason(_ page: WizardPage) -> String {
        let c = model.course
        switch page {
        case .info:
            return "コースの名前（「新しいコース」以外）と物語を書いてね"
        case .question(let id):
            guard let q = c.question(id) else { return "" }
            var list = CreationGuide.missing(q)
            if !hasNamedPlace(q.place) { list.append("置く場所の名前") }
            return "まだ：\(list.joined(separator: "・"))"
        case .place, .finalePlace:
            return "「ここに置く」を押して、部屋に置いてね"
        case .join(let id):
            guard let t = c.turn(id) else { return "" }
            if t.answers.first.map({ ["こ", ""].contains($0) }) ?? true { return "ターンの答えを決めてね" }
            return "つないだ結果と、ターンの答えがちがいます"
        case .finale:
            var list = CreationGuide.missing(c.finale.asQuestion)
            if !hasNamedPlace(c.finale.place) { list.append("置く場所の名前") }
            return "まだ：\(list.joined(separator: "・"))"
        case .map:
            return "「部屋の地図を保存」を押してね"
        case .check:
            return "エラーを直してね（タップで直す画面へ）"
        }
    }

    // MARK: 見た目

    private func title(_ page: WizardPage) -> String {
        let c = model.course
        switch page {
        case .info: return "コースの名前と物語を決めよう"
        case .question(let id): return "\(c.question(id)?.title ?? "")の問題を考えよう"
        case .place(let id): return "\(c.question(id)?.title ?? "")を部屋に置こう"
        case .join(let id): return "\(c.turn(id)?.title ?? "")の答えをつなごう"
        case .finale: return "大謎を考えよう"
        case .finalePlace: return "大謎を部屋に置こう"
        case .map: return "部屋の地図を保存しよう"
        case .check: return "最後のチェック"
        }
    }

    private func location(_ page: WizardPage) -> String? {
        let c = model.course
        switch page {
        case .question(let id), .place(let id):
            return CreationGuide.location(of: id, in: c)
        case .join(let id):
            let i = (c.turns.firstIndex { $0.id == id } ?? 0) + 1
            return "ターン\(i)/\(c.turns.count)「\(c.turn(id)?.title ?? "")」"
        case .finale, .finalePlace:
            return "大謎（最後の謎）"
        default:
            return nil
        }
    }

    private func header(page: WizardPage, index: Int, total: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("ステップ \(index + 1) / \(total)").font(.system(size: 12, weight: .bold)).foregroundStyle(PlayStyle.gold)
                Spacer()
                if let loc = location(page) {
                    Text("いま：\(loc)").font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            ProgressView(value: Double(index), total: Double(max(total - 1, 1))).tint(PlayStyle.gold)
            Text(title(page)).font(.system(size: 20, weight: .bold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(.systemBackground))
    }

    private func bottomBar(pages: [WizardPage], index: Int, done: Bool, page: WizardPage) -> some View {
        VStack(spacing: 6) {
            if !done {
                Text(reason(page)).font(PlayStyle.small).foregroundStyle(PlayStyle.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 10) {
                Button {
                    if index > 0 { current = pages[index - 1] }
                } label: {
                    Text("← 戻る").frame(maxWidth: 100, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(index == 0)
                if page == .check {
                    Button("完成！ 作る画面へ") { finish() }
                        .buttonStyle(PrimaryButtonStyle(color: done ? PlayStyle.green : .gray))
                        .disabled(!done)
                } else {
                    Button("次へ →") {
                        try? store.save(model.course)
                        model.dirty = false
                        if index + 1 < pages.count { current = pages[index + 1] }
                    }
                    .buttonStyle(PrimaryButtonStyle(color: done ? PlayStyle.blue : .gray))
                    .disabled(!done)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    @ViewBuilder
    private func content(_ page: WizardPage) -> some View {
        switch page {
        case .info:
            CourseInfoView(model: model)
        case .question(let id):
            if let q = model.question(id) {
                WizardQuestionForm(model: model, question: q)
            }
        case .place(let id):
            placeContent(model.course.question(id)?.place, key: id)
        case .join(let id):
            if let t = model.turn(id) {
                WizardJoinForm(model: model, turn: t, isLastTurn: model.course.turns.last?.id == id) { next in current = next }
            }
        case .finale:
            WizardFinaleForm(model: model)
        case .finalePlace:
            placeContent(model.course.finale.place, key: "finale")
        case .map:
            if ar.isSupported {
                PlacementView(model: model, mapOnly: true).id("map")
            } else {
                simulatorNote("部屋の地図は実機で保存します。ここでは次へ進めます。")
            }
        case .check:
            ValidationView(model: model)
        }
    }

    @ViewBuilder
    private func placeContent(_ placeID: String?, key: String) -> some View {
        if let placeID {
            if ar.isSupported {
                PlacementView(model: model, focus: placeID, locked: true).id(key)
            } else {
                simulatorNote("AR は実機で動きます。ここでは置いたものとして次へ進めます。")
            }
        } else {
            simulatorNote("前のページで置く場所の名前を決めてね")
        }
    }

    private func simulatorNote(_ text: String) -> some View {
        Text(text).multilineTextAlignment(.center).foregroundStyle(.secondary).padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.secondarySystemBackground))
    }

    /// 問題を考えるページに来たら、その謎の置き場所を用意しておく（名前はあとで直せる）
    private func ensurePlace(for page: WizardPage) {
        switch page {
        case .question(let id):
            if model.course.question(id)?.place == nil { model.addPlace(forQuestion: id) }
        case .finale:
            if model.course.finale.place == nil { model.addPlace(forQuestion: model.course.finale.id) }
        default:
            break
        }
    }

    private func finish() {
        try? store.save(model.course)
        model.dirty = false
        store.markSetupDone(model.course.id)
    }
}

// MARK: - 問題を考える

private struct WizardQuestionForm: View {
    var model: EditorModel
    @Binding var question: Question

    var body: some View {
        Form {
            Section {
                TextField("名前（例 小問A）", text: $question.title)
                Picker("種類", selection: $question.kind) {
                    Text("解く謎").tag(QuestionKind.solve)
                    Text("仕掛け").tag(QuestionKind.gimmick)
                }
                .pickerStyle(.segmented)
            } header: {
                Text("① カード")
            } footer: {
                Text(question.kind == .solve ? "解く謎：カードを読んで答える謎" : "仕掛け：部屋で何かすると答えが出る謎")
            }
            Section("② 問題") {
                TextField("問題の文", text: Binding(
                    get: { CreationGuide.placeholderPrompts.contains(question.prompt.text) ? "" : question.prompt.text },
                    set: { question.prompt.text = $0 }
                ), axis: .vertical)
                .lineLimit(2...6)
            }
            WizardAnswerSection(answers: $question.answers, hints: $question.hints)
            if question.kind == .gimmick {
                WizardGimmickSection(model: model, gimmick: $question.gimmick)
            }
            WizardPlaceNameSection(model: model, placeID: question.place)
        }
    }
}

/// 正解とヒント
private struct WizardAnswerSection: View {
    @Binding var answers: [String]
    @Binding var hints: [String]

    var body: some View {
        Section {
            TextField("正解（ひらがな。、で区切ると別の書き方も）", text: Binding(
                get: { answers.filter { !CreationGuide.placeholderAnswers.contains($0) }.joined(separator: "、") },
                set: { answers = EditorModel.split($0) }
            ))
            if let first = answers.first, !CreationGuide.placeholderAnswers.contains(first) {
                LabeledContent("文字の数", value: "\(Answers.letters(of: first).count) 文字（\(Answers.isHiragana(first) ? "ひらがな" : "取り出しに使えない")）")
            }
            TextField("ヒント（1 行に 1 つ・なくてもよい）", text: Binding(
                get: { hints.joined(separator: "\n") },
                set: { hints = $0.split(separator: "\n").map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
            ), axis: .vertical)
            .lineLimit(1...4)
        } header: {
            Text("③ 正解とヒント")
        } footer: {
            Text("ターンの答えは、小問の正解から文字を取り出して作ります。取り出しに使うならひらがなにしてね。")
        }
    }
}

/// 仕掛けの小問：答えを出す仕掛け
private struct WizardGimmickSection: View {
    var model: EditorModel
    @Binding var gimmick: String?

    var body: some View {
        Section {
            Picker("答えを出す仕掛け", selection: $gimmick) {
                Text("まだない").tag(String?.none)
                ForEach(model.course.gimmicks, id: \.id) { Text($0.title).tag(Optional($0.id)) }
            }
            if let gimmick {
                NavigationLink(value: EditRoute.gimmick(gimmick)) {
                    Label("仕掛けの中身を決める（もし・いつ・どうなる）", systemImage: "gearshape")
                }
            } else {
                Button {
                    gimmick = model.addGimmick()
                } label: {
                    Label("新しい仕掛けを作る", systemImage: "plus")
                }
            }
        } header: {
            Text("仕掛け")
        }
    }
}

/// 置く場所の名前
private struct WizardPlaceNameSection: View {
    var model: EditorModel
    var placeID: String?

    var body: some View {
        if let placeID, let i = model.course.places.firstIndex(where: { $0.id == placeID }) {
            Section {
                TextField("置く場所の名前（例 本棚の上）", text: Binding(
                    get: { model.course.places.indices.contains(i) ? model.course.places[i].label : "" },
                    set: { v in model.update { if $0.places.indices.contains(i) { $0.places[i].label = v } } }
                ))
            } header: {
                Text("④ 部屋のどこに置く？")
            } footer: {
                Text("次のページで、実際の部屋に置きます。")
            }
        }
    }
}

// MARK: - 答えをつなぐ

private struct WizardJoinForm: View {
    var model: EditorModel
    @Binding var turn: Turn
    var isLastTurn: Bool
    var go: (WizardPage) -> Void

    var body: some View {
        Form {
            Section {
                ForEach(turn.questions, id: \.id) { q in
                    LabeledContent(q.title, value: q.answers.first ?? "")
                }
            } header: {
                Text("このターンの小問の正解")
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
                            .font(.system(size: 20, weight: .bold)).frame(width: 30).foregroundStyle(PlayStyle.gold)
                    }
                }
                .onDelete { turn.join.picks.remove(atOffsets: $0) }
                Button("＋ 文字を足す") {
                    if let q = turn.questions.first { turn.join.picks.append(JoinPick(question: q.id, index: 1)) }
                }
                HStack {
                    Text("つないだ結果")
                    Spacer()
                    Text(joined ?? "—").font(.system(size: 20, weight: .bold)).kerning(3)
                }
            } header: {
                Text("① 正解から文字を取り出す")
            } footer: {
                Text("例：小問A の 1 文字目＋小問B の 2 文字目 … のように並べると、ターンの答えになります。")
            }
            Section {
                TextField("ターンの答え", text: Binding(
                    get: { turn.answers.filter { $0 != "こ" }.joined(separator: "、") },
                    set: { turn.answers = EditorModel.split($0) }
                ))
                if let j = joined {
                    Button("つないだ結果「\(j)」を答えにする") { turn.answers = [j] }
                }
            } header: {
                Text("② ターンの答え")
            }
            Section {
                Button {
                    if let id = model.addQuestion(to: turn.id, kind: .solve) { go(.question(id)) }
                } label: {
                    Label("このターンに小問を足す", systemImage: "plus.rectangle.on.rectangle")
                }
                if isLastTurn {
                    Button {
                        let id = model.addTurn()
                        if let q = model.course.turn(id)?.questions.first { go(.question(q.id)) }
                    } label: {
                        Label("ターンを足す（大謎の前にもう 1 区切り）", systemImage: "plus.square.on.square")
                    }
                }
            } header: {
                Text("足りなければ")
            }
        }
    }

    private func letter(_ p: JoinPick) -> String {
        guard let q = turn.questions.first(where: { $0.id == p.question }) else { return "？" }
        do { return String(try Answers.pick(from: q, index: p.index)) } catch { return "✗" }
    }

    private var joined: String? { try? Answers.joined(turn) }
}

// MARK: - 大謎

private struct WizardFinaleForm: View {
    var model: EditorModel

    var body: some View {
        let f = model.finale
        Form {
            Section {
                TextField("問題の文", text: Binding(
                    get: { CreationGuide.placeholderPrompts.contains(f.wrappedValue.prompt.text) ? "" : f.wrappedValue.prompt.text },
                    set: { f.wrappedValue.prompt.text = $0 }
                ), axis: .vertical)
                .lineLimit(2...6)
            } header: {
                Text("① 問題")
            } footer: {
                Text("大謎は最後の謎。それまでの謎や置き場所を伏線として使おう。")
            }
            WizardAnswerSection(answers: f.answers, hints: f.hints)
            Section("伏線として使うもの（なくてもよい）") {
                ForEach(candidates, id: \.id) { c in
                    Toggle(c.label, isOn: Binding(
                        get: { f.wrappedValue.uses.contains(c.id) },
                        set: { on in
                            if on { f.wrappedValue.uses.append(c.id) } else { f.wrappedValue.uses.removeAll { $0 == c.id } }
                        }
                    ))
                }
            }
            WizardPlaceNameSection(model: model, placeID: f.wrappedValue.place)
        }
    }

    private var candidates: [(id: String, label: String)] {
        model.course.places.filter { $0.id != model.course.finale.place }.map { ($0.id, "📍 \($0.label)") }
            + model.course.turns.flatMap { $0.questions.map { ($0.id, "🃏 \($0.title)") } }
    }
}
