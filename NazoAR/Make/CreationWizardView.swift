import NazoCore
import SwiftUI

/// 作る手順の 1 ページ
enum WizardPage: Hashable {
    case intro
    case info
    case question(String)
    case place(String)
    case join(String)
    case finale
    case finalePlace
    case map
    case check

    /// カメラの映像を出すページか
    var usesCamera: Bool {
        switch self {
        case .place, .finalePlace, .map: true
        default: false
        }
    }
}

/// 作る手順の画面。1 ページずつ進み、そのページのこと（問題を考える・部屋に置く…）が終わるまで「次へ」を押せない。
/// 最後まで終えると、全体の作る画面（CourseEditorView）に切り替わる。
struct CreationWizardView: View {
    var model: EditorModel
    @Environment(CourseStore.self) private var store
    @Environment(ARController.self) private var ar
    @State private var current: WizardPage?
    @State private var showGlossary = false
    /// キーボードが出ている間は、入力欄が隠れないように上の案内をしまう
    @State private var typing = false
    @State private var saveFailed = false
    /// 検証は重いので、コースが変わったときだけ行う
    @State private var report = ValidationReport(issues: [])

    var body: some View {
        let pages = Self.pages(model.course)
        let page = current.flatMap { pages.contains($0) ? $0 : nil } ?? firstUndone(pages)
        let index = pages.firstIndex(of: page) ?? 0
        let done = isDone(page) || page == .intro
        let reachable = pages.firstIndex(of: firstUndone(pages)) ?? 0
        VStack(spacing: 0) {
            if !typing {
                CourseMapBar(nodes: mapNodes(pages: pages), current: page, reachableIndex: reachable, pages: pages) { current = $0 }
            }
            header(page: page)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)  // 案内が大きくなりすぎて、入力欄が隠れないように
            content(page)
                .frame(maxHeight: .infinity)
            bottomBar(pages: pages, index: index, done: done, page: page)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)  // 案内が大きくなりすぎて、入力欄が隠れないように
        }
        .navigationTitle(model.course.title == "新しいコース" ? "謎を作る" : model.course.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showGlossary = true } label: { Label("言葉の意味", systemImage: "questionmark.circle") }
            }
        }
        .sheet(isPresented: $showGlossary) { GlossarySheet() }
        .alert("保存できませんでした", isPresented: $saveFailed) {
            Button("OK") {}
        } message: {
            Text("書いた内容は画面に残っています。iPhone の空き容量を確かめて、もう一度押してね。")
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { typing = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { typing = false }
        }
        .onChange(of: model.course, initial: true) { report = Validator.validate(model.course) }
        .onAppear { if current == nil { current = firstUndone(pages) } }
        .onChange(of: page) { ensurePlace(for: page) }
        .onAppear { ensurePlace(for: page) }
    }

    // MARK: ページの並び

    static func pages(_ c: Course) -> [WizardPage] {
        var list: [WizardPage] = [.intro, .info]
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

    /// まだ何も書いていない（大きさを選び直してよい）コースか
    private var isUntouched: Bool {
        let c = model.course
        return (c.title.isEmpty || c.title == "新しいコース") && c.story.isEmpty
            && !c.turns.flatMap(\.questions).contains { CreationGuide.isThought($0) }
    }

    /// 上の全体マップの丸
    private func mapNodes(pages: [WizardPage]) -> [MapNode] {
        let c = model.course
        var nodes: [MapNode] = [MapNode(id: "info", label: "物語", icon: "book", group: nil, pages: [.intro, .info])]
        for (ti, t) in c.turns.enumerated() {
            for q in t.questions {
                nodes.append(MapNode(id: q.id, label: q.title, icon: q.kind == .gimmick ? "gearshape" : "doc.text",
                                     group: "ターン\(ti + 1)", pages: [.question(q.id), .place(q.id)]))
            }
            nodes.append(MapNode(id: "join:" + t.id, label: "つなぐ", icon: "link", group: "ターン\(ti + 1)", pages: [.join(t.id)]))
        }
        nodes.append(MapNode(id: "finale", label: "大謎", icon: "flag.checkered", group: nil, pages: [.finale, .finalePlace]))
        nodes.append(MapNode(id: "map", label: "地図", icon: "map", group: nil, pages: [.map]))
        nodes.append(MapNode(id: "check", label: "完成", icon: "checkmark.seal", group: nil, pages: [.check]))
        return nodes.map { n in
            var n = n
            n.done = n.pages.allSatisfy { isDone($0) || $0 == .intro }
            return n
        }
    }

    // MARK: 終わったか

    private func isDone(_ page: WizardPage) -> Bool {
        let c = model.course
        switch page {
        case .intro:
            return !isUntouched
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
            return report.isPlayable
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
        case .intro:
            return ""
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
            if t.answers.first.map({ ["こ", ""].contains($0) }) ?? true { return "小問の答えの文字をタップして、ターンの答えを作ってね" }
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
        case .intro: return "作り方を選ぼう"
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

    /// 今いる所を、全体の中の位置として言う（例：ターン1 の 2 問目（全 3 問）・2 つのうち 1 つ目：問題を考える）
    private func subtitle(_ page: WizardPage) -> String {
        let c = model.course
        switch page {
        case .intro: return "はじめに：全体の流れ"
        case .info: return "はじめに：遊ぶ人が最初に読むもの"
        case .question(let id), .place(let id):
            guard let t = c.turn(containing: id) else { return "" }
            let ti = (c.turns.firstIndex { $0.id == t.id } ?? 0) + 1
            let qi = (t.questions.firstIndex { $0.id == id } ?? 0) + 1
            let step: String
            if case .question = page { step = "その1 問題を考える" } else { step = "その2 部屋に置く" }
            return "ターン\(ti)（全\(c.turns.count)）の \(qi) 問目（全\(t.questions.count)問）・\(step)"
        case .join(let id):
            let ti = (c.turns.firstIndex { $0.id == id } ?? 0) + 1
            return "ターン\(ti)（全\(c.turns.count)）のしめくくり"
        case .finale: return "最後の謎・その1 問題を考える"
        case .finalePlace: return "最後の謎・その2 部屋に置く"
        case .map: return "仕上げ"
        case .check: return "仕上げ"
        }
    }

    private func header(page: WizardPage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !typing {
                Text(subtitle(page)).font(.caption.bold()).foregroundStyle(PlayStyle.goldText)
            }
            Text(title(page)).font(typing ? .subheadline.bold() : .title3.bold())
            if !typing {
                // ページごとに、開く・たたむを決め直す
                ExplainCard(page: page).id(page)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(.systemBackground))
    }

    private func bottomBar(pages: [WizardPage], index: Int, done: Bool, page: WizardPage) -> some View {
        VStack(spacing: 6) {
            if !done, !typing {
                Text(reason(page)).font(PlayStyle.small).foregroundStyle(PlayStyle.redText)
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
                    Button(page == .intro ? "はじめる →" : "次へ →") {
                        guard saveCourse() else { return }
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
        case .intro:
            IntroPage(model: model, canResize: isUntouched || model.untouchedHunt != nil)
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
            ValidationView(model: model, report: report)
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

    /// 保存する。できなかったら知らせて、次へ進まない
    private func saveCourse() -> Bool {
        do {
            try store.save(model.course)
            model.dirty = false
            return true
        } catch {
            saveFailed = true
            return false
        }
    }

    private func finish() {
        guard saveCourse() else { return }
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
            } header: {
                Text("① カード")
            }
            Section("② 問題") {
                TextField("問題の文", text: Binding(
                    get: { CreationGuide.placeholderPrompts.contains(question.prompt.text) ? "" : question.prompt.text },
                    set: { question.prompt.text = $0 }
                ), axis: .vertical)
                .lineLimit(2...6)
            }
            PuzzleSection(turn: model.course.turn(containing: question.id), questionID: question.id, prompt: $question.prompt, answers: $question.answers, hints: $question.hints)
            WizardAnswerSection(answers: $question.answers, hints: $question.hints)
            if question.kind == .gimmick {
                WizardGimmickSection(model: model, gimmick: $question.gimmick)
            }
            WizardPlaceNameSection(model: model, placeID: question.place)
            RevealSection(model: model, questionID: question.id)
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
                ForEach(model.course.gimmicks.filter { !Reveal.isTemplateGimmick($0.id) }, id: \.id) { Text($0.title).tag(Optional($0.id)) }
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

/// 小問の答えを文字のタイルで並べ、タップで取り出す。並べた文字がそのままターンの答えになる。
private struct WizardJoinForm: View {
    var model: EditorModel
    @Binding var turn: Turn
    var isLastTurn: Bool
    var go: (WizardPage) -> Void

    var body: some View {
        Form {
            Section {
                ForEach(turn.questions, id: \.id) { q in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(q.title).font(.system(size: 13, weight: .bold)).foregroundStyle(.secondary)
                        if let a = q.answers.first, Answers.isHiragana(a) {
                            HStack(spacing: 6) {
                                ForEach(Array(Answers.letters(of: a).enumerated()), id: \.offset) { i, ch in
                                    Button {
                                        turn.join.picks.append(JoinPick(question: q.id, index: i + 1))
                                        sync()
                                    } label: {
                                        LetterTile(text: String(ch), picked: isPicked(q.id, i + 1))
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        } else {
                            Text("ひらがなの答えだけ使えます（今の答え：\(q.answers.first ?? "なし")）")
                                .font(PlayStyle.small).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("① 文字をタップして取り出す")
            } footer: {
                Text("タップした順に下に並びます。同じ小問から何文字取ってもかまいません。")
            }
            Section {
                if turn.join.picks.isEmpty {
                    Text("まだ並んでいません").foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 6) {
                        ForEach(Array(turn.join.picks.enumerated()), id: \.offset) { i, p in
                            Button {
                                turn.join.picks.remove(at: i)
                                sync()
                            } label: {
                                LetterTile(text: letter(p), picked: true, removable: true)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    Button("全部消す", role: .destructive) {
                        turn.join.picks.removeAll()
                        sync()
                    }
                }
            } header: {
                Text("② ならべた文字 ＝ ターンの答え")
            } footer: {
                Text("タップすると 1 文字消えます。遊ぶ人は、この文字を順に並べてターンの答えを入力します。")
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

    private func isPicked(_ q: String, _ index: Int) -> Bool {
        turn.join.picks.contains { $0.question == q && $0.index == index }
    }

    private func letter(_ p: JoinPick) -> String {
        guard let q = turn.questions.first(where: { $0.id == p.question }) else { return "？" }
        do { return String(try Answers.pick(from: q, index: p.index)) } catch { return "✗" }
    }

    /// 並べた文字をそのままターンの答えにする
    private func sync() {
        if let j = try? Answers.joined(turn), !j.isEmpty {
            turn.answers = [j]
        } else {
            turn.answers = []
        }
    }
}

private struct LetterTile: View {
    var text: String
    var picked: Bool
    var removable = false

    var body: some View {
        Text(text)
            .font(.system(size: 20, weight: .bold))
            .frame(width: 40, height: 44)
            .foregroundStyle(picked ? .black : .primary)
            .background(picked ? PlayStyle.gold : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .topTrailing) {
                if removable {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(.white, .black.opacity(0.5))
                        .offset(x: 4, y: -4)
                }
            }
    }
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
            PuzzleSection(questionID: model.course.finale.id, prompt: f.prompt, answers: f.answers, hints: f.hints)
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
            RevealSection(model: model, questionID: model.course.finale.id)
        }
    }

    private var candidates: [(id: String, label: String)] {
        model.course.places.filter { $0.id != model.course.finale.place }.map { ($0.id, "📍 \($0.label)") }
            + model.course.turns.flatMap { $0.questions.map { ($0.id, "🃏 \($0.title)") } }
    }
}
