import NazoCore
import SwiftUI

/// 小問・大謎を考えるページの分け方。1 ページで決めるのは 1 つだけ
enum QuestionStep: Hashable {
    /// 答えを先に決める（答えに合う暗号の紙をすすめられるように）。そのあと問題
    case answer, prompt, gimmick
    /// 謎の出し方と名前（どれも、なくてもよい）
    case extras
}

/// 作る手順の 1 ページ
enum WizardPage: Hashable {
    case intro
    case title
    case story
    case question(String, QuestionStep)
    case place(String)
    /// カギの宝箱で、カギを部屋に隠すとき、そのカギを置く（謎の ID）
    case keyPlace(String)
    /// ターンのヒントの言葉を先に決める（ターンの ID）
    case turnWord(String)
    /// ヒントの言葉で解いて出てくる、ターンの答えを決める（ターンの ID）
    case turnAnswer(String)
    /// 部屋に置くメモを置く（メモのアイテム ID）
    case memoPlace(String)
    /// 時刻で姿が変わる物を置く（物の ID）
    case propPlace(String)
    case join(String)
    case finale(QuestionStep)
    case finalePlace
    case map
    case check

    /// 説明を、上の見出しに出すページ（カメラ・えらぶだけのページ）
    var showsGuideInHeader: Bool { usesCamera || self == .intro || self == .check }

    /// カメラの映像を出すページか
    var usesCamera: Bool {
        switch self {
        case .place, .keyPlace, .finalePlace, .map, .memoPlace, .propPlace: true
        default: false
        }
    }
}

/// 作る手順の画面。1 ページでやることは 1 つだけ。上に絵と一言、真ん中にさわる所、下にボタン 1 つ。
/// 全体の地図とくわしい説明は、ごちゃごちゃしないように右上のボタンの中に入れる。
/// 最後まで終えると、全体の作る画面（CourseEditorView）に切り替わる。
struct CreationWizardView: View {
    var model: EditorModel
    @Environment(CourseStore.self) private var store
    @Environment(ARController.self) private var ar
    @State private var current: WizardPage?
    @State private var showGlossary = false
    @State private var showMap = false
    /// キーボードが出ている間は、入力欄が隠れないように上の絵をしまう
    @State private var typing = false
    @State private var saveFailed = false
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: StepField?
    /// 検証は重いので、コースが変わったときだけ行う
    @State private var report = ValidationReport(issues: [])

    var body: some View {
        let pages = Self.pages(model.course)
        let page = current.flatMap { pages.contains($0) ? $0 : nil } ?? firstUndone(pages)
        let index = pages.firstIndex(of: page) ?? 0
        let done = isDone(page) || page == .intro
        VStack(spacing: 0) {
            ProgressView(value: Double(index), total: Double(max(pages.count - 1, 1)))
                .tint(PlayStyle.green)
                .accessibilityLabel("全体の進み具合")
            header(page: page, done: done)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)  // 案内が大きくなりすぎて、入力欄が隠れないように
            content(page)
                .frame(maxHeight: .infinity)
                .environment(\.stepFocus, $focus)
                .environment(\.pageGuide, PageHelp.guide(page, model.course))
                .environment(\.guideFolded, typing)
            bottomBar(pages: pages, index: index, done: done, page: page)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                // 「前のページへ戻る」とまちがえないように、ことばで書く。書いた所まで保存して閉じる
                Button("保存して閉じる") { if saveCourse() { dismiss() } }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { showMap = true } label: { Label("全体を見る", systemImage: "list.bullet") }
                Button { showGlossary = true } label: { Label("くわしい説明", systemImage: "questionmark.circle") }
            }
        }
        .sheet(isPresented: $showGlossary) { GlossarySheet(guide: PageHelp.guide(page, model.course)) }
        .sheet(isPresented: $showMap) {
            CourseMapSheet(nodes: mapNodes(pages: pages), current: page, reachableIndex: pages.firstIndex(of: firstUndone(pages)) ?? 0, pages: pages) {
                current = $0
                showMap = false
            }
        }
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
        func steps(_ kind: QuestionKind) -> [QuestionStep] {
            kind == .gimmick ? [.answer, .prompt, .gimmick, .extras] : [.answer, .prompt, .extras]
        }
        var list: [WizardPage] = [.intro, .title, .story]
        for t in c.turns {
            list.append(.turnWord(t.id))
            for q in t.questions { list += steps(q.kind).map { .question(q.id, $0) } + [.place(q.id)] + keyPage(q.id) + memoPages(q.id) }
            // ヒントの言葉のターンは、つなぎ方は自動。代わりに、言葉で解いた答えを決める
            list.append(t.clue != nil ? .turnAnswer(t.id) : .join(t.id))
        }
        list += steps(c.finale.asQuestion.kind).map { .finale($0) } + [.finalePlace] + keyPage(c.finale.id) + memoPages(c.finale.id) + (c.roomStart == nil ? [] : c.timeProps.map { .propPlace($0.id) }) + [.map, .check]
        return list

        /// カギを部屋に隠す宝箱なら、カギを置くページ
        func keyPage(_ id: String) -> [WizardPage] {
            c.reveal(of: id)?.keyPlace == nil ? [] : [.keyPlace(id)]
        }

        /// この謎に付けたメモを置くページ
        func memoPages(_ id: String) -> [WizardPage] {
            c.memos(of: id).map { .memoPlace($0.id) }
        }
    }

    private func firstUndone(_ pages: [WizardPage]) -> WizardPage {
        pages.first { !isDone($0) } ?? .check
    }

    /// 次のページ。もう中身ができている所（宝さがしの謎など）は飛ばして、まだの所へ進む
    private func next(after index: Int, in pages: [WizardPage]) -> WizardPage {
        var i = index + 1
        while i < pages.count - 1 {
            let skip = switch pages[i] {
            case .title: isDone(.title) && isDone(.story)
            case .story: pages[index] == .intro && isDone(.story)
            case .question(let id, let step): !isSame(pages[index], question: id) && (step == .answer ? isThought(id) : true)
            case .finale(let step): !isFinale(pages[index]) && (step == .answer ? CreationGuide.isThought(model.course.finale.asQuestion) : true)
            case .place, .keyPlace, .finalePlace, .join, .map, .turnWord, .turnAnswer, .memoPlace, .propPlace: isDone(pages[i])
            default: false
            }
            if !skip { break }
            i += 1
        }
        return pages[min(i, pages.count - 1)]
    }

    private func isThought(_ id: String) -> Bool { model.course.question(id).map(CreationGuide.isThought) ?? true }

    private func isSame(_ page: WizardPage, question id: String) -> Bool {
        if case .question(id, _) = page { true } else { false }
    }

    /// 置くページのすぐあとに続く、カギを置くページ
    private func following(_ page: WizardPage, in pages: [WizardPage]) -> [WizardPage] {
        guard let i = pages.firstIndex(of: page) else { return [] }
        return Array(pages[(i + 1)...].prefix {
            switch $0 {
            case .keyPlace, .memoPlace: true
            default: false
            }
        })
    }

    private func isFinale(_ page: WizardPage) -> Bool {
        if case .finale = page { true } else { false }
    }

    /// まだ何も書いていない（大きさを選び直してよい）コースか
    private var isUntouched: Bool {
        let c = model.course
        return (c.title.isEmpty || c.title == "新しいコース") && c.story.isEmpty
            && !c.turns.flatMap(\.questions).contains { CreationGuide.isThought($0) }
    }

    /// 「全体を見る」の行
    private func mapNodes(pages: [WizardPage]) -> [MapNode] {
        let c = model.course
        var nodes: [MapNode] = [MapNode(id: "info", label: "名前と物語", icon: "book.fill", group: nil, pages: [.title, .story])]
        for t in c.turns {
            nodes.append(MapNode(id: "word:" + t.id, label: "ヒントの言葉", icon: "key.horizontal.fill", group: t.title, pages: [.turnWord(t.id)]))
            for q in t.questions {
                nodes.append(MapNode(id: q.id, label: q.title, icon: q.kind == .gimmick ? "gearshape.fill" : "questionmark.bubble.fill",
                                     group: t.title, pages: pages.filter { isSame($0, question: q.id) } + [.place(q.id)]
                                        + following(.place(q.id), in: pages)))
            }
            if t.clue != nil {
                nodes.append(MapNode(id: "answer:" + t.id, label: "問題用紙", icon: "doc.text.fill", group: t.title, pages: [.turnAnswer(t.id)]))
            } else {
                nodes.append(MapNode(id: "join:" + t.id, label: "答えをつなぐ", icon: "link", group: t.title, pages: [.join(t.id)]))
            }
        }
        nodes.append(MapNode(id: "finale", label: "大謎", icon: "flag.checkered", group: nil, pages: pages.filter(isFinale) + [.finalePlace]
                                + following(.finalePlace, in: pages)))
        for case .propPlace(let id) in pages {
            nodes.append(MapNode(id: "prop:" + id, label: c.timeProps.first { $0.id == id }?.name ?? "", icon: "sun.and.horizon.fill", group: nil, pages: [.propPlace(id)]))
        }
        nodes.append(MapNode(id: "map", label: "部屋の地図", icon: "map.fill", group: nil, pages: [.map]))
        nodes.append(MapNode(id: "check", label: "完成", icon: "checkmark.seal.fill", group: nil, pages: [.check]))
        return nodes.map { n in
            var n = n
            n.done = n.pages.allSatisfy(isDone)
            return n
        }
    }

    // MARK: 終わったか

    private func isDone(_ page: WizardPage) -> Bool {
        let c = model.course
        func step(_ q: Question, _ s: QuestionStep) -> Bool {
            let missing = CreationGuide.missing(q)
            return switch s {
            // 紙の答えが正解とちがうままでは、遊ぶ人が正解できない
            case .prompt: !missing.contains("問題の文") && (q.prompt.puzzle?.matches(q.answers) ?? true)
            // 合言葉を先に決めたターンでは、取り出す文字が答えに入っていること
            case .answer: !missing.contains("正解")
                && (c.requiredLetter(for: q.id).map { ch in q.answers.first.map { Answers.letters(of: $0).contains(ch) } ?? false } ?? true)
            case .gimmick: q.gimmick != nil
            // 置き場所は、そのページを開いたときに用意する。考える前から「まだ」にしない
            case .extras: q.place == nil || hasNamedPlace(q.place)
            }
        }
        switch page {
        case .intro:
            return !isUntouched
        case .title:
            return !c.title.isEmpty && c.title != "新しいコース"
        case .story:
            return !c.story.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .question(let id, let s):
            return c.question(id).map { step($0, s) } ?? true
        case .place(let id):
            return placed(c.question(id)?.place)
        case .keyPlace(let id):
            return placed(c.reveal(of: id)?.keyPlace)
        case .turnWord(let id):
            guard let t = c.turn(id) else { return true }
            if t.clue != nil { return true }
            // 前の作り方（答えを先に書いて、つなぎ方を選ぶ）でできているターンも、できたことにする
            return Answers.joinMatchesOfficial(t) && !(t.answers.first.map { ["こ", ""].contains($0) } ?? true)
        case .turnAnswer(let id):
            guard let t = c.turn(id) else { return true }
            guard let a = t.answers.first?.trimmingCharacters(in: .whitespaces), !a.isEmpty else { return false }
            return Answers.normalize(a) != Answers.normalize(t.clue ?? "")
        case .memoPlace(let id):
            return placed(c.item(id)?.place)
        case .propPlace(let id):
            return placed(propPlace(id))
        case .join(let id):
            guard let t = c.turn(id) else { return true }
            return Answers.joinMatchesOfficial(t) && !(t.answers.first.map { ["こ", ""].contains($0) } ?? true)
        case .finale(let s):
            return step(c.finale.asQuestion, s)
        case .finalePlace:
            return placed(c.finale.place)
        case .map:
            return !ar.isSupported || store.hasWorldMap(c.id)
        case .check:
            return report.isPlayable
        }
    }

    private func propPlace(_ id: String) -> String? { model.course.timeProps.first { $0.id == id }?.place }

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

    // MARK: 見た目

    /// 絵と、今やること（短く 1 つだけ）
    private func headline(_ page: WizardPage, done: Bool) -> (icon: String, text: String) {
        func step(_ s: QuestionStep) -> (String, String) {
            switch s {
            case .answer: ("checkmark.bubble.fill", "先に、答えを決めよう")
            case .prompt: ("questionmark.bubble.fill", "その答えになる問題を作ろう")
            case .gimmick: ("gearshape.fill", "答えを出す仕掛けを作ろう")
            case .extras: ("sparkles", "部屋に どう出すか えらぼう")
            }
        }
        switch page {
        case .intro: return ("map.fill", "どうやって作る？")
        case .title: return ("textformat", "コースの名前を決めよう")
        case .story: return ("book.fill", "物語を書こう")
        case .question(_, let s), .finale(let s): return step(s)
        case .place, .finalePlace: return ("mappin.and.ellipse", done ? "置けた！" : CameraTodo.place(ar: ar))
        case .keyPlace: return ("key.fill", done ? "カギを隠せた！" : "宝箱のカギを、部屋のどこかに隠そう")
        case .join: return ("link", "文字をえらんで合言葉を作ろう")
        case .turnWord: return ("key.horizontal.fill", done ? "ヒントの言葉が決まった！" : "「ヒントの言葉」を決めよう")
        case .turnAnswer: return ("doc.text.fill", done ? "ターンの答えが決まった！" : "ターンの答えを決めよう")
        case .memoPlace: return ("note.text", done ? "メモを置けた！" : "メモを部屋に置こう")
        case .propPlace: return ("sun.and.horizon.fill", done ? "置けた！" : "時刻で変わる物を 部屋に置こう")
        case .map: return ("map.fill", done ? "地図を保存できた！" : CameraTodo.map(ar: ar))
        case .check: return ("checkmark.seal.fill", done ? "完成！" : "赤い所をタップして直そう")
        }
    }

    /// どの謎の話か（小さく 1 つ）
    private func owner(_ page: WizardPage) -> String? {
        switch page {
        case .question(let id, _), .place(let id): model.course.question(id)?.title
        case .keyPlace(let id): id == model.course.finale.id ? "大謎のカギ" : "\(model.course.question(id)?.title ?? "")のカギ"
        case .join(let id), .turnWord(let id), .turnAnswer(let id): model.course.turn(id).map { "\($0.title)（小問のまとまり）" }
        case .memoPlace(let id): model.course.question(ofMemo: id).map { "\($0.title)のメモ" }
        case .propPlace(let id): model.course.timeProps.first { $0.id == id }?.name
        case .finale, .finalePlace: "大謎"
        default: nil
        }
    }

    private func header(page: WizardPage, done: Bool) -> some View {
        let h = headline(page, done: done)
        // カメラのページは映像を広く、文字を書く間は入力欄を広く見せたいので、小さくする
        let small = typing || page.usesCamera
        return HStack(spacing: 14) {
            Image(systemName: h.icon)
                .font(small ? .headline : .title2)
                .foregroundStyle(.black)
                .frame(width: small ? 36 : 56, height: small ? 36 : 56)
                .background(PlayStyle.gold, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if let owner = owner(page) { Text(owner).font(.caption.bold()).foregroundStyle(.secondary) }
                Text(h.text).font(small ? .headline : .title3.bold()).fixedSize(horizontal: false, vertical: true)
                // 入力のページでは、中の「この画面でやること」に出す
                if page.showsGuideInHeader {
                    Text(PageHelp.guide(page, model.course).what).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, small ? 8 : 16)
        .accessibilityElement(children: .combine)
    }

    private func bottomBar(pages: [WizardPage], index: Int, done: Bool, page: WizardPage) -> some View {
        HStack(spacing: 10) {
            Button {
                if index > 0 { current = pages[index - 1] }
            } label: {
                // アイコンだけだと戻れると気づきにくいので、ことばも出す
                Label("戻る", systemImage: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .frame(minWidth: 88, minHeight: PlayStyle.minTap)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("前のページへ戻る")
            .opacity(index == 0 ? 0 : 1)
            .disabled(index == 0)
            if done {
                Button(page == .intro ? "はじめる" : page == .check ? "完成！" : "次へ") {
                    if page == .check { finish(); return }
                    guard saveCourse() else { return }
                    current = next(after: index, in: pages)
                }
                .buttonStyle(PrimaryButtonStyle(color: page == .check ? PlayStyle.green : PlayStyle.blue))
            } else if let (field, label) = field(page) {
                Button(label) { focus = field }
                    .buttonStyle(PrimaryButtonStyle(color: PlayStyle.gold, textColor: .black))
                    .opacity(typing ? 0 : 1)
            } else {
                // 「次へ」がないわけを書く
                Text(typing ? "" : todo(page)).font(.footnote.bold()).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    /// 下のボタンで、キーボードを出す欄
    private func field(_ page: WizardPage) -> (StepField, String)? {
        switch page {
        case .title: (.title, "名前を書く")
        case .story: (.story, "物語を書く")
        case .turnWord: (.answer, "言葉を書く")
        case .question(let id, .prompt): paperIsOff(model.course.question(id)) ? nil : (.prompt, "問題を書く")
        case .finale(.prompt): paperIsOff(model.course.finale.asQuestion) ? nil : (.prompt, "問題を書く")
        case .question(_, .answer), .finale(.answer): (.answer, "答えを書く")
        default: nil
        }
    }

    private func paperIsOff(_ q: Question?) -> Bool { q.map { !($0.prompt.puzzle?.matches($0.answers) ?? true) } ?? false }

    /// 何をすれば「次へ」が出るか
    private func todo(_ page: WizardPage) -> String {
        switch page {
        case .place, .finalePlace, .keyPlace, .memoPlace, .propPlace: "部屋に置くと「次へ」が出るよ"
        case .turnAnswer: "「ターンの答え」を書くと「次へ」が出るよ"
        case .join: "文字をえらぶと「次へ」が出るよ"
        case .map: "地図を保存すると「次へ」が出るよ"
        case .check: "赤い所を直すと「完成！」が出るよ"
        case .question(_, .prompt), .finale(.prompt): "答えに合う紙にすると「次へ」が出るよ"
        case .question(_, .gimmick), .finale(.gimmick): "仕掛けを作ると「次へ」が出るよ"
        default: ""
        }
    }

    @ViewBuilder
    private func content(_ page: WizardPage) -> some View {
        @Bindable var model = model
        switch page {
        case .intro:
            IntroPage(model: model, canResize: isUntouched || model.untouchedHunt != nil)
        case .title:
            Form {
                StepGuideSection()
                TextField("例：消えた宝箱の鍵", text: Binding(
                    get: { model.course.title == "新しいコース" ? "" : model.course.title },
                    set: { model.course.title = $0 }
                ))
                .font(.title3)
                .stepField(.title)
            }
        case .story:
            Form {
                StepGuideSection()
                TextField("例：おじいちゃんが宝箱の鍵をかくした。謎を解いて見つけよう！", text: $model.course.story, axis: .vertical)
                    .lineLimit(5...10)
                    .stepField(.story)
            }
        case .question(let id, let step):
            if let q = model.question(id) {
                WizardQuestionStep(model: model, questionID: id, step: step, title: q.title, prompt: q.prompt, answers: q.answers, hints: q.hints, gimmick: q.gimmick)
                    .id(page)
            }
        case .finale(let step):
            let f = model.finale
            WizardQuestionStep(model: model, questionID: model.course.finale.id, step: step, title: f.title, prompt: f.prompt, answers: f.answers, hints: f.hints, gimmick: f.gimmick)
                .id(page)
        case .place(let id):
            placeContent(model.course.question(id)?.place, key: id)
        case .keyPlace(let id):
            placeContent(model.course.reveal(of: id)?.keyPlace, key: "key:" + id)
        case .turnWord(let id):
            WizardTurnWordForm(model: model, turnID: id).id(page)
        case .turnAnswer(let id):
            WizardTurnAnswerForm(model: model, turnID: id).id(page)
        case .memoPlace(let id):
            placeContent(model.course.item(id)?.place, key: id)
        case .propPlace(let id):
            placeContent(propPlace(id), key: "prop:" + id)
        case .join(let id):
            if let t = model.turn(id) {
                WizardJoinForm(model: model, turn: t, isLastTurn: model.course.turns.last?.id == id) { current = .question($0, .answer) }
            }
        case .finalePlace:
            placeContent(model.course.finale.place, key: "finale")
        case .map:
            if ar.isSupported {
                PlacementView(model: model, mapOnly: true) {
                    // 保存している間に別のページへ動いていたら、そのままにする
                    if current == .map { current = .check }
                }
                .id("map")
            } else {
                simulatorNote("部屋の地図は実機で保存します。")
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
                simulatorNote("AR は実機で動きます。")
            }
        }
    }

    private func simulatorNote(_ text: String) -> some View {
        Text(text).multilineTextAlignment(.center).foregroundStyle(.secondary).padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.secondarySystemBackground))
    }

    /// 謎のページに来たら、その謎の置き場所を用意しておく（名前はあとで直せる）
    private func ensurePlace(for page: WizardPage) {
        switch page {
        case .question(let id, _), .place(let id):
            if model.course.question(id)?.place == nil { model.addPlace(forQuestion: id) }
        case .finale, .finalePlace:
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

// MARK: - 謎を考える（小問と大謎で同じ）

private struct WizardQuestionStep: View {
    var model: EditorModel
    var questionID: String
    var step: QuestionStep
    @Binding var title: String
    @Binding var prompt: Prompt
    @Binding var answers: [String]
    @Binding var hints: [String]
    @Binding var gimmick: String?
    @State private var pickingGimmick = false

    var body: some View {
        Form {
            StepGuideSection()
            switch step {
            case .prompt:
                if let a = answers.first, !CreationGuide.placeholderAnswers.contains(a) {
                    Section { LabeledContent("この謎の答え") { Text("「\(a)」").font(.headline).foregroundStyle(.primary) } }
                }
                Section {
                TextField("例：絶望の反対は？", text: Binding(
                    get: { CreationGuide.placeholderPrompts.contains(prompt.text) ? "" : prompt.text },
                    set: { prompt.text = $0 }
                ), axis: .vertical)
                .lineLimit(3...8)
                .stepField(.prompt)
                } header: { Text("問題の文（遊ぶ人が読む）") }
                PuzzleSection(turn: nil, questionID: questionID, required: model.course.requiredLetter(for: questionID), compact: true, prompt: $prompt, answers: $answers, hints: $hints)
            case .answer:
                if let ch = model.course.requiredLetter(for: questionID) {
                    let ok = answers.first.map { Answers.letters(of: $0).contains(ch) } ?? false
                    Section {
                        Label(ok ? "「\(String(ch))」が入っています。ヒントの言葉に使えます" : "答えに「\(String(ch))」を入れてね（何文字目でもOK）",
                              systemImage: ok ? "checkmark.circle.fill" : "character.cursor.ibeam")
                            .font(.headline)
                            .foregroundStyle(ok ? PlayStyle.greenText : PlayStyle.goldText)
                    }
                }
                Section {
                    TextField("例：きぼう", text: Binding(
                        get: { answers.filter { !CreationGuide.placeholderAnswers.contains($0) }.joined(separator: "、") },
                        set: { answers = EditorModel.split($0) }
                    ))
                    .font(.title3)
                    .stepField(.answer)
                } footer: {
                    if prompt.puzzle != nil {
                        Text("暗号の紙も、この答えに合わせて作り直します。")
                    } else if let a = answers.first, !a.isEmpty, !Answers.isHiragana(a) { Text("ひらがなだけで書くと、答えに合う暗号の紙を すすめられるよ") }
                }
                .modifier(FollowAnswer(prompt: $prompt, answers: $answers, hints: $hints))
                if let ch = model.course.requiredLetter(for: questionID), answers.first.map({ CreationGuide.placeholderAnswers.contains($0) }) ?? true {
                    let words = PuzzleMaker.answerWords(containing: ch)
                    if !words.isEmpty {
                        Section {
                            FlowLayout(spacing: 8) {
                                ForEach(words, id: \.name) { w in
                                    Button("\(w.emoji) \(w.name)") { answers = [w.name] }.buttonStyle(.bordered).tint(PlayStyle.blueText)
                                }
                            }
                        } header: { Text("「\(String(ch))」が入った言葉の例") } footer: { Text("タップすると、答えに入ります。") }
                    }
                }
                SpokenAnswerSection(model: model, answerID: questionID)
                // 暗号の紙が、答えに合わせて変わるのを見せる
                if let p = prompt.puzzle {
                    Section("いまの暗号の紙") {
                        PaperPreview(puzzle: p)
                        if !p.matches(answers) {
                            Label("この紙は「\(p.recipe.answer)」用です。次の画面で、新しい答えに合う紙に かえよう", systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote.bold()).foregroundStyle(PlayStyle.redText)
                        }
                    }
                }
                DisclosureGroup("困ったときのヒントも書く（なくてもよい）") {
                    TextField("1 行に 1 つ", text: Binding(
                        get: { hints.joined(separator: "\n") },
                        set: { hints = $0.split(separator: "\n").map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
                    ), axis: .vertical)
                    .lineLimit(2...4)
                }
            case .gimmick:
                if let gimmick {
                    NavigationLink(value: EditRoute.gimmick(gimmick)) { Label("仕掛けの中身を決める", systemImage: "gearshape") }
                } else {
                    Button { gimmick = model.addGimmick() } label: { Label("仕掛けを作る", systemImage: "plus.circle.fill").font(.headline) }
                    Button { pickingGimmick = true } label: { Label("作っておいた仕掛けから選ぶ", systemImage: "tray.and.arrow.down.fill") }
                        .sheet(isPresented: $pickingGimmick) {
                            GimmickPickerSheet(model: model, question: questionID) { gimmick = $0 }
                        }
                }
            case .extras:
                if questionID == model.course.finale.id { TrailSection(model: model, simple: true) }
                RevealSection(model: model, questionID: questionID, simple: true)
                TimedClueSection(model: model, questionID: questionID)
                MemoSection(model: model, questionID: questionID, simple: true)
                DisclosureGroup("名前を変える") {
                    if let place = model.course.question(questionID)?.place, let i = model.course.places.firstIndex(where: { $0.id == place }) {
                        LabeledContent("場所") {
                            TextField("本棚の上", text: Binding(
                                get: { model.course.places.indices.contains(i) ? model.course.places[i].label : "" },
                                set: { v in model.update { if $0.places.indices.contains(i) { $0.places[i].label = v } } }
                            ))
                            .multilineTextAlignment(.trailing)
                        }
                    }
                    LabeledContent("カード") { TextField("小問A", text: $title).multilineTextAlignment(.trailing) }
                }
            }
        }
        .puzzleSheets()
    }
}

// MARK: - 答えをつなぐ

/// 小問の答えを文字のタイルで並べ、タップで取り出す。並べた文字がそのままターンの答えになる。
private struct WizardJoinForm: View {
    var model: EditorModel
    @Binding var turn: Turn
    var isLastTurn: Bool
    /// 足した小問へ
    var go: (String) -> Void

    var body: some View {
        Form {
            StepGuideSection()
            Section {
                ForEach(turn.questions, id: \.id) { q in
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
                        Text("「\(q.answers.first ?? "")」は ひらがなでないので使えません").font(PlayStyle.small).foregroundStyle(.secondary)
                    }
                }
            }
            Section("合言葉（タップで消す）") {
                if turn.join.picks.isEmpty {
                    Text("？").font(.title2.bold()).foregroundStyle(.tertiary).frame(minHeight: 44)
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
                }
            }
            DisclosureGroup("謎を足す") {
                Button("小問を足す") {
                    if let id = model.addQuestion(to: turn.id, kind: .solve) { go(id) }
                }
                if isLastTurn {
                    Button("ターンを足す") {
                        let id = model.addTurn()
                        if let q = model.course.turn(id)?.questions.first { go(q.id) }
                    }
                }
            }
        }
        // ひな形の 1 文字が残っていると、選んだつもりがないのに並んで見えるので消しておく
        .onAppear { if turn.answers.first == "こ" { turn.join.picks.removeAll(); sync() } }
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

/// ターンのヒントの言葉を先に決めるページ。文字の数だけ小問を作り、それぞれの答えにその文字を入れてもらう
private struct WizardTurnWordForm: View {
    var model: EditorModel
    var turnID: String
    @State private var text = ""
    @State private var error: String?

    var body: some View {
        let turn = model.course.turn(turnID)
        let current = turn?.clue ?? turn?.answers.first.flatMap { Answers.isHiragana($0) && $0 != "こ" ? $0 : nil }
        Form {
            StepGuideSection()
            Section {
                // ボタンは欄の横に置く（下に置くと、小さい画面でキーボードに隠れる）
                HStack {
                    TextField("例：つなげろ", text: $text)
                        .font(.title2)
                        .onSubmit(apply)
                        .stepField(.answer)
                    if !text.isEmpty, text != current {
                        Button(current == nil ? "決める" : "変える", action: apply)
                            .bold()
                            .buttonStyle(.borderedProminent)
                            .tint(PlayStyle.blue)
                    }
                }
            } header: {
                Text("ヒントの言葉（ひらがな \(Course.turnWordLength.lowerBound)〜\(Course.turnWordLength.upperBound) 文字）")
            } footer: {
                if let error { Text(error).foregroundStyle(PlayStyle.redText) }
            }
            if current == nil {
                Section("迷ったら、ここからえらぼう") {
                    ForEach(Self.examples, id: \.word) { e in
                        Button { text = e.word; apply() } label: {
                            HStack {
                                Text(e.word).font(.headline).foregroundStyle(PlayStyle.blueText)
                                Spacer()
                                Text(e.does).font(.footnote).foregroundStyle(Color.secondary)
                            }
                        }
                    }
                }
            }
            Section("遊ぶ人から見た流れ") {
                TurnFlowDiagram(word: current, answers: turn?.questions.map { $0.answers.first ?? "？" } ?? [], turnAnswer: nil, now: .word,
                                isLast: model.course.turns.last?.id == turnID)
            }
            if let current, let turn {
                Section("この言葉になるように、小問を \(Answers.letters(of: current).count)つ 作ります") {
                    ForEach(Array(Answers.letters(of: current).enumerated()), id: \.offset) { i, ch in
                        HStack {
                            Text(String(ch)).font(.title3.bold()).frame(width: 36, height: 36)
                                .background(PlayStyle.gold.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                            Text(i < turn.questions.count ? turn.questions[i].title : "小問").bold()
                            Text("の答えに「\(String(ch))」を入れる").foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .onAppear { text = current ?? "" }
    }

    private static let examples = [(word: "つなげろ", does: "光を 線でつなぐ（空中ペン）"), (word: "おおごえ", does: "声で答える（拡声器）"), (word: "うえみろ", does: "部屋の上を見る")]

    private func apply() {
        let word = text.trimmingCharacters(in: .whitespaces)
        guard Answers.isHiragana(word), Course.turnWordLength.contains(Answers.letters(of: word).count) else {
            error = "ひらがな \(Course.turnWordLength.lowerBound)〜\(Course.turnWordLength.upperBound) 文字で書いてね"
            return
        }
        error = nil
        model.update { $0.setTurnWord(turnID, word) }
    }
}

/// 小問を全部書いたあと、ターンのまとめの問題用紙（マスと、上下の文）とターンの答えを決めるページ。
/// 例：小問の答えをつなぐと「つなげろ」→ 空中ペンで光を結ぶ → 浮かんだ「ほし」がターンの答え
private struct WizardTurnAnswerForm: View {
    var model: EditorModel
    var turnID: String

    var body: some View {
        let course = model.course
        if let ti = course.turns.firstIndex(where: { $0.id == turnID }) {
            let turn = course.turns[ti]
            let clue = turn.clue ?? ""
            let trail = course.trail
            let mine = trail?.afterTurn == turnID
            // このターンの、部屋に置いた（結べる）小問
            let candidates = course.trailCandidates.filter { q in turn.questions.contains { $0.id == q.id } }
            Form {
                StepGuideSection()
                Section {
                    TextField("例：ほし、N", text: Binding(
                        get: { turn.answers.joined(separator: "、") },
                        set: { v in
                            model.update { c in
                                let old = c.turns[ti].answers.first ?? ""
                                c.turns[ti].answers = EditorModel.split(v)
                                // 光を結ぶと浮かぶ文字も、答えに合わせる（自分で別の文字や空にしていたら、変えない）
                                if let t = c.trail, t.afterTurn == turnID, !old.isEmpty, t.revealText == old { c.setTrail(t.with(revealText: c.turns[ti].answers.first ?? "")) }
                            }
                        }
                    ))
                    .font(.title3)
                    .stepField(.answer)
                } header: {
                    Text("ターンの答え（遊ぶ人が最後に入れる言葉）")
                } footer: {
                    if let a = turn.answers.first, Answers.normalize(a) == Answers.normalize(clue) {
                        Text("ヒントの言葉と同じだと、文字を集めるだけで解けてしまいます。ちがう言葉にしてね").foregroundStyle(PlayStyle.redText)
                    }
                }
                Section("遊ぶ人から見た流れ") {
                    TurnFlowDiagram(word: clue, answers: turn.questions.map { $0.answers.first ?? "？" }, turnAnswer: turn.answers.first, now: .answer,
                                    isLast: course.turns.last?.id == turnID)
                }
                SpokenAnswerSection(model: model, answerID: turnID)
                Section {
                    Toggle(isOn: Binding(
                        get: { mine },
                        set: { on in
                            model.update { c in
                                if on {
                                    // はじめは、結んだ線の形そのものが答え（文字は浮かべない）
                                    c.setTrail(Trail(order: candidates.map(\.id), pen: true, afterTurn: turnID))
                                } else {
                                    c.setTrail(nil)
                                }
                            }
                        }
                    )) {
                        Label("🖊️ 空中ペンで光を結ぶと、この答えが分かる", systemImage: "pencil.tip")
                    }
                    .disabled(!mine && candidates.count < Trail.minCount)
                    if mine, let trail {
                        let answer = turn.answers.first ?? ""
                        Picker("答えの見せ方", selection: Binding(
                            get: { trail.revealText.isEmpty },
                            set: { shape in model.update { $0.setTrail(trail.with(revealText: shape ? "" : answer)) } }
                        )) {
                            Text("線の形が答え").tag(true)
                            Text("文字が浮かぶ").tag(false)
                        }
                        .pickerStyle(.segmented)
                        .disabled(answer.isEmpty)
                        if trail.revealText.isEmpty, !answer.isEmpty {
                            LetterShapeGuide(letter: answer, names: trail.order.compactMap { course.question($0)?.title })
                        }
                    }
                } header: {
                    Text("答えの見つけ方（なくてもよい）")
                } footer: {
                    if !mine && candidates.count < Trail.minCount {
                        Text("部屋に置いた小問が \(Trail.minCount) つ以上あると使えます。使わないときは、ヒントの言葉のとおりにすると答えが分かるように、部屋の物などで工夫しよう。")
                    } else if trail != nil && !mine {
                        Text("いまは別の所で光を結ぶ仕掛けを使っています。オンにすると、こちらに付け替えます。")
                    } else if mine, trail?.revealText.isEmpty == true {
                        Text("小問を全部解いたら、空中ペンで光を順に結べます。結んだ線が「\(turn.answers.first ?? "")」に見えるように、小問を置こう。遊ぶ人が立つ所から、全部の光が一度に画面に入る広さがおすすめ。場所は、右上の一覧から小問を開いて置き直せます。")
                    } else {
                        Text("ヒントの言葉が分かったら（小問を全部解いたら）、空中ペンで光を順に結べます。結ぶと、線の終わりに答えが浮かびます。")
                    }
                }
                if mine { TrailSection(model: model, simple: true) }
                TurnSheetSection(model: model, turnID: turnID)
            }
        }
    }
}
