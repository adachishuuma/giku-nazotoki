import NazoCore
import SwiftUI

/// 小問・大謎を考えるページの分け方。1 ページで決めるのは 1 つだけ
enum QuestionStep: Hashable {
    case prompt, answer, gimmick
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
    /// 通ってきたページ（「戻る」で、来た順に戻るため。ページを飛ばして進むことがあるので、並びの 1 つ前ではない）
    @State private var history: [WizardPage] = []
    /// 作り方ムービー（はじめての人には、最初に 1 回出す）
    @State private var showMovie = false
    @AppStorage("seenCourseMovie") private var seenMovie = false
    @State private var showGlossary = false
    @State private var showMap = false
    /// キーボードが出ている間は、入力欄が隠れないように上の絵をしまう
    @State private var typing = false
    @State private var saveFailed = false
    @State private var confirmLeave = false
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: StepField?
    /// 検証は重いので、コースが変わったときだけ行う
    @State private var report = ValidationReport(issues: [])
    /// 作り方の練習で、スポットライトを当てる所の位置
    @State private var spots = TutorialSpots()

    var body: some View {
        let pages = Self.pages(model.course)
        let page = current.flatMap { pages.contains($0) ? $0 : nil } ?? firstUndone(pages)
        let index = pages.firstIndex(of: page) ?? 0
        let done = isDone(page) || page == .intro
        VStack(spacing: 0) {
            if typing {
                ProgressView(value: Double(index), total: Double(max(pages.count - 1, 1)))
                    .tint(PlayStyle.green)
                    .accessibilityLabel("全体の進み具合")
            } else {
                MapBar(nodes: mapNodes(pages: pages), current: page) { showMap = true }
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            header(page: page, done: done)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)  // 案内が大きくなりすぎて、入力欄が隠れないように
            // このページでやること（言葉を知らない人にも分かるように、いつも出す。カメラのページと、書いている間はしまう）
            if !typing && !page.usesCamera && page != .intro {
                let help = PageHelp.text(page)
                PageExplainBox(what: help.what, example: help.example)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .padding(.bottom, 8)
                    .id(page)
            }
            content(page)
                .frame(maxHeight: .infinity)
                .environment(\.stepFocus, $focus)
            bottomBar(pages: pages, index: index, done: done, page: page)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        // 作り方の練習：やる所だけ明るく抜き、ほかは押せないようにする
        .environment(\.tutorialSpots, model.tutorial ? spots : nil)
        .overlay {
            if let step = tutorialStep(page) {
                SpotlightOverlay(step: step, frames: spots.frames) { model.tutorial = false }
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
        }
        .onChange(of: tutorialStep(page), initial: true) { _, step in
            // 欄にスポットライトが移ったら、その欄にキーボードを出す（欄まで画面も動く）
            guard case .field(let f)? = step?.spots.first else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                focus = f
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { confirmLeave = true } label: { Label("メニューに戻る", systemImage: "chevron.backward").labelStyle(.titleAndIcon) }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { showMovie = true } label: { Label("作り方ムービー", systemImage: "play.rectangle") }
                Button { showMap = true } label: { Label("手順の地図", systemImage: "map.fill") }
                Button { showGlossary = true } label: { Label("くわしい説明", systemImage: "questionmark.circle") }
            }
        }
        .sheet(isPresented: $showGlossary) { GlossarySheet(page: page) }
        .sheet(isPresented: $showMovie, onDismiss: { seenMovie = true }) { CourseMovieView() }
        .sheet(isPresented: $showMap) {
            CourseMapSheet(nodes: mapNodes(pages: pages), current: page, reachableIndex: pages.firstIndex(of: firstUndone(pages)) ?? 0, pages: pages) {
                move(to: $0, from: page)
                showMap = false
            }
        }
        .alert("メニューに戻りますか？", isPresented: $confirmLeave) {
            Button("戻る", role: .destructive, action: leaveWithoutSaving)
            Button("このまま続ける", role: .cancel) {}
        } message: {
            Text("今戻ると、このページで入力した内容は保存されません。")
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
        .onAppear {
            #if DEBUG
            // 開発用：ムービーの撮影の見本（-NazoMovie）
            if let scene = MovieDemo.scene {
                current = MovieDemo.startPage(scene, course: model.course)
                return
            }
            #endif
            if current == nil { current = firstUndone(pages) }
            // はじめて作る人には、まず全体の形をムービーで見せる
            if !seenMovie { showMovie = true }
        }
        #if DEBUG
        .task {
            if let scene = MovieDemo.scene, !model.tutorial { await MovieDemo.run(scene, model: model) { focus = $0 } }
        }
        #endif
        .onChange(of: page) { ensurePlace(for: page) }
        .onAppear { ensurePlace(for: page) }
    }

    // MARK: ページの並び

    static func pages(_ c: Course) -> [WizardPage] {
        /// 問題と答えは 1 ページで書く（ページが多いと面倒なため）。出し方などの工夫は、同じページの「もっと工夫する」にたたむ。
        /// 仕掛けを自分で組み立てる作り方はなくしたので、仕掛けのページもない
        func steps(_ kind: QuestionKind) -> [QuestionStep] { [.prompt] }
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
            // 書きかけの謎（戻ってから「次へ」を押したときなど）は飛ばさない。書き終えた謎だけ飛ばす
            case .question(let id, _): !isSame(pages[index], question: id) && isThought(id) && isDone(pages[i])
            case .finale: !isFinale(pages[index]) && CreationGuide.isThought(model.course.finale.asQuestion) && isDone(pages[i])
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
        var nodes: [MapNode] = [MapNode(id: "info", label: "名前と物語", icon: "book.fill", group: "はじめに", pages: [.title, .story],
                                        detail: "題名と、遊ぶ人が最初に読む話")]
        for t in c.turns {
            nodes.append(MapNode(id: "word:" + t.id, label: "キーワード", icon: "key.horizontal.fill", group: t.title, pages: [.turnWord(t.id)],
                                 detail: "小問の答えの文字を並べると出てくる言葉"))
            for q in t.questions {
                nodes.append(MapNode(id: q.id, label: q.title, icon: q.effectiveAnswerKind == .number ? "number" : "questionmark.bubble.fill",
                                     group: t.title, pages: pages.filter { isSame($0, question: q.id) } + [.place(q.id)]
                                        + following(.place(q.id), in: pages),
                                     detail: q.effectiveAnswerKind == .number ? "問題と答え（数字）を書いて、部屋に置く" : "問題と答えを書いて、部屋に置く"))
            }
            if t.clue != nil {
                nodes.append(MapNode(id: "answer:" + t.id, label: "問題用紙", icon: "doc.text.fill", group: t.title, pages: [.turnAnswer(t.id)],
                                     detail: "答えを書きこむまとめの紙と、ターンの答え"))
            } else {
                nodes.append(MapNode(id: "join:" + t.id, label: "答えをつなぐ", icon: "link", group: t.title, pages: [.join(t.id)],
                                     detail: "答えの文字を選んで並べ、キーワードを作る"))
            }
        }
        nodes.append(MapNode(id: "finale", label: "大謎", icon: "flag.checkered", group: "最後の謎", pages: pages.filter(isFinale) + [.finalePlace]
                                + following(.finalePlace, in: pages), detail: "問題と答えを書いて、部屋に置く"))
        for case .propPlace(let id) in pages {
            nodes.append(MapNode(id: "prop:" + id, label: c.timeProps.first { $0.id == id }?.name ?? "", icon: "sun.and.horizon.fill", group: "最後の謎",
                                 pages: [.propPlace(id)], detail: "時刻で姿が変わる物を、部屋に置く"))
        }
        nodes.append(MapNode(id: "map", label: "部屋の地図", icon: "map.fill", group: "しあげ", pages: [.map], detail: "部屋をぐるっと映して保存する"))
        nodes.append(MapNode(id: "check", label: "完成", icon: "checkmark.seal.fill", group: "しあげ", pages: [.check], detail: "最後まで遊べるか、アプリが確かめる"))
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
            // 問題・正解・置き場所の名前を、1 ページでまとめて書く
            case .prompt: !missing.contains("問題の文") && step(q, .answer) && step(q, .extras)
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
        #if DEBUG
        if MovieDemo.scene == "place" { return MovieDemoState.shared.placed }
        #endif
        if !ar.isSupported { return true }
        return CreationGuide.isPlaced(id, course: model.course, ar: ar)
    }

    // MARK: 見た目

    /// 絵と、今やること（短く 1 つだけ）
    private func headline(_ page: WizardPage, done: Bool) -> (icon: String, text: String) {
        func step(_ s: QuestionStep) -> (String, String) {
            switch s {
            case .prompt: ("questionmark.bubble.fill", "問題と答えを書こう")
            case .answer: ("checkmark.bubble.fill", "正解をひらがなで書こう")
            case .gimmick: ("gearshape.fill", "答えを出す仕掛けを作ろう")
            case .extras: ("sparkles", "謎の出し方をえらぼう")
            }
        }
        switch page {
        case .intro: return ("map.fill", "どうやって作る？")
        case .title: return ("textformat", "コースの名前を決めよう")
        case .story: return ("book.fill", "物語を書こう")
        case .question(_, let s), .finale(let s): return step(s)
        case .place, .finalePlace: return ("mappin.and.ellipse", done ? "置けた！" : CameraTodo.place(ar: ar))
        case .keyPlace: return ("key.fill", done ? "カギを隠せた！" : "宝箱のカギを、部屋のどこかに隠そう")
        case .join: return ("link", "文字をえらんでキーワードを作ろう")
        case .turnWord: return ("key.horizontal.fill", done ? "キーワードが決まった！" : "このターンのキーワードを決めよう")
        case .turnAnswer: return ("doc.text.fill", done ? "まとめの紙ができた！" : "ターンのまとめ（問題用紙）を作ろう")
        case .memoPlace: return ("note.text", done ? "メモを置けた！" : "メモを部屋に置こう")
        case .propPlace: return ("sun.and.horizon.fill", done ? "置けた！" : "時刻で変わる物を 部屋に置こう")
        case .map: return ("map.fill", done ? "地図を保存できた！" : CameraTodo.map(ar: ar))
        case .check: return ("checkmark.seal.fill", done ? "完成！" : "赤い所をタップして直そう")
        }
    }

    /// ページごとの、ムービーの場面
    static func movieRange(_ page: WizardPage) -> ClosedRange<Int> {
        switch page {
        case .intro: MovieScene.range(.overview, .finale)
        case .title, .story: MovieScene.range(.overview, .order)
        case .turnWord: MovieScene.range(.keyword)
        case .question: MovieScene.range(.solve, .pick)
        case .place, .keyPlace, .finalePlace, .memoPlace, .propPlace, .map: MovieScene.range(.room)
        case .join: MovieScene.range(.pick)
        case .turnAnswer: MovieScene.range(.paper)
        case .finale: MovieScene.range(.finale)
        case .check: MovieScene.range(.todo)
        }
    }

    /// どの謎の話か（小さく 1 つ）
    private func owner(_ page: WizardPage) -> String? {
        switch page {
        case .question(let id, _), .place(let id): model.course.question(id)?.title
        case .keyPlace(let id): id == model.course.finale.id ? "大謎のカギ" : "\(model.course.question(id)?.title ?? "")のカギ"
        case .join(let id), .turnWord(let id), .turnAnswer(let id): model.course.turn(id)?.title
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
            }
            Spacer(minLength: 0)
            // この手順のムービーの場面へ
            PageMovieButton(range: Self.movieRange(page))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, small ? 8 : 16)
    }

    private func bottomBar(pages: [WizardPage], index: Int, done: Bool, page: WizardPage) -> some View {
        HStack(spacing: 10) {
            Button {
                if let last = history.popLast() {
                    current = last
                } else if index > 0 {
                    current = pages[index - 1]
                }
            } label: {
                // アイコンだけだと戻れると気づきにくいので、ことばも出す
                Label("戻る", systemImage: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .frame(minWidth: 88, minHeight: PlayStyle.minTap)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("前のページへ戻る")
            .opacity(index == 0 && history.isEmpty ? 0 : 1)
            .disabled(index == 0 && history.isEmpty)
            if done {
                Button(page == .intro ? "はじめる" : page == .check ? "完成！" : "次へ") {
                    if page == .check { finish(); return }
                    guard saveCourse() else { return }
                    move(to: next(after: index, in: pages), from: page)
                }
                .buttonStyle(PrimaryButtonStyle(color: page == .check ? PlayStyle.green : PlayStyle.blue))
                .tutorialSpot(.next)
            } else if let field = field(page) {
                Button("書く") { focus = field }
                    .buttonStyle(PrimaryButtonStyle(color: PlayStyle.gold, textColor: .black))
                    .opacity(typing ? 0 : 1)
            } else {
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func field(_ page: WizardPage) -> StepField? {
        switch page {
        case .title: .title
        case .story: .story
        case .question(_, .prompt), .finale(.prompt): .prompt
        case .question(_, .answer), .finale(.answer): .answer
        default: nil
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
                ExampleText(text: "消えた宝箱の鍵")
                TextField("コースの名前を書く", text: Binding(
                    get: { model.course.title == "新しいコース" ? "" : model.course.title },
                    set: { model.course.title = $0 }
                ))
                .font(.title3)
                .stepField(.title)
            }
        case .story:
            Form {
                ExampleText(text: "おじいちゃんが宝箱の鍵をかくした。謎を解いて見つけよう！")
                TextField("物語を書く（2〜3 行でOK）", text: $model.course.story, axis: .vertical)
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
                WizardJoinForm(model: model, turn: t, isLastTurn: model.course.turns.last?.id == id) { move(to: .question($0, .prompt), from: page) }
            }
        case .finalePlace:
            placeContent(model.course.finale.place, key: "finale")
        case .map:
            if ar.isSupported {
                PlacementView(model: model, mapOnly: true) {
                    // 保存している間に別のページへ動いていたら、そのままにする
                    if current == .map { move(to: .check, from: .map) }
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
            if ar.isSupported || isDemoPlace {
                PlacementView(model: model, focus: placeID, locked: true).id(key)
            } else {
                simulatorNote("AR は実機で動きます。")
            }
        }
    }

    /// 開発用：ムービーの撮影で、3D の部屋に置く見本
    private var isDemoPlace: Bool {
        #if DEBUG
        MovieDemo.scene == "place"
        #else
        false
        #endif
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

    /// 保存せずにメニューへ戻る。最後に「次へ」で保存した所まで戻してから閉じる
    private func leaveWithoutSaving() {
        if let saved = store.course(model.course.id) { model.course = saved }
        model.dirty = false
        dismiss()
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

    /// 別のページへ進む。来たページを覚えておき、「戻る」で来た順に戻れるようにする
    private func move(to target: WizardPage, from page: WizardPage) {
        guard target != page else { return }
        history.append(page)
        current = target
    }

    /// 作り方の練習で、今のページでやること（練習でなければ nil）
    private func tutorialStep(_ page: WizardPage) -> TutorialStep? {
        guard model.tutorial else { return nil }
        let done = isDone(page)
        func question(_ q: Question) -> TutorialStep {
            if done { return TutorialStep(spots: [.next], text: "書けた！「次へ」を押そう") }
            let text = q.prompt.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty || CreationGuide.placeholderPrompts.contains(q.prompt.text) {
                return TutorialStep(spots: [.field(.prompt)], text: "① 問題の文を書こう（例：絶望の反対は？）")
            }
            if let ch = model.course.requiredLetter(for: q.id) {
                return TutorialStep(spots: [.field(.answer)], text: "③ 正解を書こう。キーワードの「\(String(ch))」が入る ことばにしてね")
            }
            return TutorialStep(spots: [.field(.answer)], text: "③ 正解を書こう")
        }
        switch page {
        case .intro:
            return TutorialStep(spots: [.next], text: "光っている所を 順にやっていくと、コースができるよ。まずは「はじめる」")
        case .title:
            return done ? TutorialStep(spots: [.next], text: "いい名前！「次へ」を押そう")
                : TutorialStep(spots: [.field(.title)], text: "コースの名前を書こう（例：消えた宝箱の鍵）")
        case .story:
            return done ? TutorialStep(spots: [.next], text: "「次へ」を押そう")
                : TutorialStep(spots: [.field(.story)], text: "遊ぶ人に読ませる 物語を 2〜3 行で書こう")
        case .turnWord:
            return done ? TutorialStep(spots: [.next], text: "キーワードが決まった！「次へ」で 小問を作ろう")
                : TutorialStep(spots: [.field(.answer), .keywordApply], text: "ゴールのキーワードを ひらがなで書いて「このキーワードにする」（例：うえみろ）")
        case .question(let id, _):
            return model.course.question(id).map(question)
        case .finale:
            return question(model.course.finale.asQuestion)
        case .place, .finalePlace, .keyPlace, .memoPlace, .propPlace:
            return done ? TutorialStep(spots: [.next], text: "置けた！「次へ」を押そう")
                : TutorialStep(spots: [.place], text: "置きたい所まで スマホを持っていって、止めて「ここに置く」")
        case .turnAnswer:
            return done ? TutorialStep(spots: [.next], text: "紙ができた！「次へ」を押そう")
                : TutorialStep(spots: [.field(.answer)], text: "ターンの答えを書こう。キーワードのとおりにやると 分かる答え（例：うえみろ → てんじょう）")
        case .map:
            return done ? TutorialStep(spots: [.next], text: "地図を保存できた！「次へ」を押そう")
                : TutorialStep(spots: [.mapSave], text: "部屋をぐるっと映してから「地図を保存」")
        case .check:
            // 直す所があるときは、赤い所を押せるように暗くしない
            return report.isPlayable ? TutorialStep(spots: [.next], text: "これで完成！「完成！」を押そう") : nil
        case .join:
            return done ? TutorialStep(spots: [.next], text: "「次へ」を押そう") : nil
        }
    }

    private func finish() {
        guard saveCourse() else { return }
        model.tutorial = false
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
    /// 出し方・メモなどの工夫（なくてもよい）を開いているか
    @State private var showMore = false

    private var kind: AnswerKind {
        (questionID == model.course.finale.id ? model.course.finale.answerKind : model.course.question(questionID)?.answerKind) ?? .word
    }

    var body: some View {
        let kind = kind
        DemoScrollable {
        Form {
            Section {
                ExampleText(text: kind == .number ? "□に入る数は？ 2・4・8・□ → 16" : "絶望の反対は？ → きぼう")
                TextField("問題の文を書く", text: Binding(
                    get: { CreationGuide.placeholderPrompts.contains(prompt.text) ? "" : prompt.text },
                    set: { prompt.text = $0 }
                ), axis: .vertical)
                .lineLimit(3...8)
                .stepField(.prompt)
            } header: {
                Text("① 問題")
            }
            PuzzleSection(turn: nil, questionID: questionID, compact: true, prompt: $prompt, answers: $answers, hints: $hints,
                          answerKind: kind, requiredLetter: model.course.requiredLetter(for: questionID)) { model.setAnswerKind($0, for: questionID) }
            Section {
                if let ch = model.course.requiredLetter(for: questionID) {
                    Label("ことば（キーワードの「\(String(ch))」を入れる小問）", systemImage: "lock.fill")
                } else {
                    Picker("答えの種類", selection: Binding(get: { kind }, set: { model.setAnswerKind($0, for: questionID) })) {
                        Text("ことば").tag(AnswerKind.word)
                        Text("数字").tag(AnswerKind.number)
                    }
                    .pickerStyle(.segmented)
                }
            } header: {
                Text("② 答えの種類")
            } footer: {
                if model.course.requiredLetter(for: questionID) != nil {
                    Text("キーワードの文字を入れる小問なので、数字の答えにはできません。数字の謎を入れたいときは、キーワードのページの「数字が答えの小問を足す」で足してね。")
                } else {
                    Text(kind == .number
                         ? "数字の答え（例：315）。キーワードには使いません。暗証番号のような謎に。"
                         : "ことばの答え（ひらがな）。答えから 1 文字取り出して、ターンのキーワードに使えます。")
                }
            }
            if kind == .word, let ch = model.course.requiredLetter(for: questionID) {
                let ok = answers.first.map { Answers.letters(of: $0).contains(ch) } ?? false
                Section {
                    Label(ok ? "「\(String(ch))」が入っています。キーワードに使えます" : "答えに「\(String(ch))」を入れてね（何文字目でもOK）",
                          systemImage: ok ? "checkmark.circle.fill" : "character.cursor.ibeam")
                        .font(.headline)
                        .foregroundStyle(ok ? PlayStyle.greenText : PlayStyle.goldText)
                } footer: {
                    Text("キーワードの文字を 1 つずつ、小問の答えに入れていきます。")
                }
            }
            Section {
                ExampleText(text: kind == .number ? "16" : "きぼう（ほかの書き方も入れるなら「きぼう、希望」）")
                TextField(kind == .number ? "正解の数字を書く" : "正解をひらがなで書く", text: Binding(
                    get: { answers.filter { !CreationGuide.placeholderAnswers.contains($0) }.joined(separator: "、") },
                    set: { answers = EditorModel.split($0) }
                ))
                .font(.title3)
                .keyboardType(kind == .number ? .numberPad : .default)
                .stepField(.answer)
                .id(DemoScrollable<EmptyView>.answerID)
            } header: {
                Text("③ 正解")
            } footer: {
                if prompt.puzzle != nil {
                    Text("暗号の紙も、この答えに合わせて作り直します。")
                } else if let a = answers.first, !a.isEmpty {
                    if kind == .number, !Answers.isNumber(a) {
                        Text("数字だけで書いてね").foregroundStyle(PlayStyle.redText)
                    } else if kind == .word, !Answers.isHiragana(a) {
                        Text("ひらがなだけにすると、キーワードに使えるよ。数字の答えなら、上で「数字」を選んでね").foregroundStyle(PlayStyle.redText)
                    }
                }
            }
            .modifier(FollowAnswer(prompt: $prompt, answers: $answers, hints: $hints))
            SpokenAnswerSection(model: model, answerID: questionID)
            // 暗号の紙が、答えに合わせて変わるのを見せる
            if let p = prompt.puzzle {
                Section("いまの暗号の紙") {
                    PaperPreview(puzzle: p)
                    if !p.matches(answers) {
                        Label("紙を解くと「\(p.recipe.answer)」。この答えでは紙を作れないので、前のままです", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.bold()).foregroundStyle(PlayStyle.redText)
                    }
                }
            }
            Section {
                DisclosureGroup("ヒントも書く（なくてもOK）") {
                    ExampleText(text: "1 つ目「反対の意味の言葉だよ」、2 つ目「き○う」")
                    TextField("1 行に 1 つ", text: Binding(
                        get: { hints.joined(separator: "\n") },
                        set: { hints = $0.split(separator: "\n").map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
                    ), axis: .vertical)
                    .lineLimit(2...4)
                }
                Button {
                    withAnimation { showMore.toggle() }
                } label: {
                    Label(showMore ? "工夫をとじる" : "もっと工夫する（なくてもOK）", systemImage: showMore ? "chevron.up" : "sparkles")
                }
            } footer: {
                if !showMore { Text("出し方（見つめると出る・宝箱など）、手がかりのメモ、場所の名前を変えるのは、ここから。") }
            }
            if showMore {
                if questionID == model.course.finale.id { TrailSection(model: model, simple: true) }
                RevealSection(model: model, questionID: questionID, simple: true)
                TimedClueSection(model: model, questionID: questionID)
                MemoSection(model: model, questionID: questionID, simple: true)
                Section("名前") {
                    if let place = model.course.question(questionID)?.place, let i = model.course.places.firstIndex(where: { $0.id == place }) {
                        LabeledContent("置く場所") {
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

/// ターンのキーワード（ヒントの言葉）を先に決めるページ。文字の数だけ小問を作り、それぞれの答えにその文字を入れてもらう
private struct WizardTurnWordForm: View {
    var model: EditorModel
    var turnID: String
    @State private var text = ""
    @State private var error: String?

    var body: some View {
        let turn = model.course.turn(turnID)
        let current = turn?.clue ?? turn?.answers.first.flatMap { Answers.isHiragana($0) && $0 != "こ" ? $0 : nil }
        Form {
            Section {
                ExampleText(text: "うえみろ（上を見ろ）・つなげろ・ほんだな")
                TextField("キーワードをひらがなで書く", text: $text)
                    .font(.title2)
                    .onSubmit(apply)
                    .stepField(.answer)
                Button(current == nil ? "このキーワードにする" : "このキーワードに変える", action: apply)
                    .disabled(text.isEmpty || text == current)
                    .tutorialSpot(.keywordApply)
            } header: {
                Text("キーワード（ひらがな \(Course.turnWordLength.lowerBound)〜\(Course.turnWordLength.upperBound) 文字）")
            } footer: {
                if let error {
                    Text(error).foregroundStyle(PlayStyle.redText)
                } else {
                    Text("遊ぶ人は、小問の答えから 1 文字ずつ取り出して並べ、このキーワードを見つけます。キーワードは「次にやること」のヒントにしよう（例：うえみろ → 天井を見ると次の謎がある）。")
                }
            }
            if let current, let turn {
                let words = turn.keywordQuestions
                Section {
                    ForEach(Array(Answers.letters(of: current).enumerated()), id: \.offset) { i, ch in
                        HStack {
                            Text(String(ch)).font(.title3.bold()).frame(width: 36, height: 36)
                                .background(PlayStyle.gold.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                            Text(i < words.count ? words[i].title : "小問").bold()
                            Text("の答えに「\(String(ch))」を入れる").foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("ことばが答えの小問（この順で作ります）")
                }
                Section {
                    ForEach(turn.questions.filter { $0.effectiveAnswerKind == .number }, id: \.id) { q in
                        Label("\(q.title)（数字が答え・キーワードに使わない）", systemImage: "number")
                    }
                    Button {
                        model.update { _ = $0.addNumberQuestion(to: turnID) }
                    } label: {
                        Label("数字が答えの小問を足す", systemImage: "plus.circle")
                    }
                } header: {
                    Text("数字が答えの小問（なくてもOK）")
                } footer: {
                    Text("答えが数字の謎（例：315）は、キーワードとは別に足せます。")
                }
            }
        }
        .onAppear { text = current ?? "" }
        #if DEBUG
        // 開発用：ムービーの撮影の見本で、キーワードを 1 文字ずつ入れて決める
        .task {
            guard MovieDemo.scene == "keyword", !model.tutorial else { return }
            try? await Task.sleep(for: .seconds(1.5))
            await MovieDemo.type(MovieDemo.keyword) { text = $0 }
            try? await Task.sleep(for: .seconds(0.6))
            apply()
        }
        #endif
    }

    private func apply() {
        let word = text.trimmingCharacters(in: .whitespaces)
        guard Answers.isHiragana(word), Course.turnWordLength.contains(Answers.letters(of: word).count) else {
            error = "キーワードは、ひらがな \(Course.turnWordLength.lowerBound)〜\(Course.turnWordLength.upperBound) 文字で書いてね"
            return
        }
        error = nil
        model.update { $0.setTurnWord(turnID, word) }
    }
}

/// 小問を全部書いたあと、ターンのまとめの問題用紙（マスと、上下の文）とターンの答えを決めるページ。
/// はじめての人に「何の画面か」が分かるよう、いちばん上に、紙の使われ方を 4 つの手順で見せる。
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
            DemoScrollable {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("問題用紙は、遊ぶ人がこのターンの答えを書きこむ紙です。この紙で、ターンをしめくくります。")
                            .font(.subheadline)
                        flow("1", "小問の答えを、紙のマスに書く")
                        flow("2", "印の行に、キーワード「\(clue)」が出てくる")
                        flow("3", "キーワードをヒントに、もう 1 つ謎を解く")
                        flow("4", "出てきた答え（ターンの答え）を入れると、次へ進める")
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("この画面で作るもの")
                } footer: {
                    Text("あなたが決めるのは「ターンの答え」だけ。紙のマスは、小問の答えから自動でできます。")
                }
                TurnSheetSection(model: model, turnID: turnID)
                Section {
                    ExampleText(text: "キーワード「つなげろ」→ 光を線で結ぶと「N」の形 → ターンの答えは「N」")
                    TextField("ターンの答えを書く", text: Binding(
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
                    .id(DemoScrollable<EmptyView>.answerID)
                } header: {
                    Text("ターンの答え")
                } footer: {
                    if let a = turn.answers.first, Answers.normalize(a) == Answers.normalize(clue) {
                        Text("キーワードと同じだと、並べるだけで解けてしまいます。ちがう言葉にしてね").foregroundStyle(PlayStyle.redText)
                    } else {
                        Text("キーワードをヒントに解いたときに出てくる答えです。")
                    }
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
                    Text("答えの出し方")
                } footer: {
                    if !mine && candidates.count < Trail.minCount {
                        Text("このターンに、部屋に置いた小問が \(Trail.minCount) つ以上あると使えます。")
                    } else if trail != nil && !mine {
                        Text("いまは別の所で光を結ぶ仕掛けを使っています。オンにすると、こちらに付け替えます。")
                    } else if mine, trail?.revealText.isEmpty == true {
                        Text("小問を全部解いたら、空中ペンで光を順に結べます。結んだ線が「\(turn.answers.first ?? "")」に見えるように、小問を置こう。遊ぶ人が立つ所から、全部の光が一度に画面に入る広さがおすすめ。場所は、右上の一覧から小問を開いて置き直せます。")
                    } else {
                        Text("ヒントの言葉が分かったら（小問を全部解いたら）、空中ペンで光を順に結べます。結ぶと、線の終わりに答えが浮かびます。")
                    }
                }
                if mine { TrailSection(model: model, simple: true) }
            }
            }
        }
    }

    private func flow(_ n: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(n).font(.caption.bold()).foregroundStyle(.white)
                .frame(width: 22, height: 22).background(PlayStyle.blue, in: Circle())
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }
}
