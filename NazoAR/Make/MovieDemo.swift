import SwiftUI
import NazoCore

/// 開発用：ムービーの撮影の見本で、書く欄まで画面を動かせるようにする（リリース版では何もしない）
struct DemoScrollable<Content: View>: View {
    static var answerID: String { "demo-answer" }
    static var note: Notification.Name { Notification.Name("NazoMovieScroll") }
    @ViewBuilder var content: Content

    var body: some View {
        #if DEBUG
        ScrollViewReader { proxy in
            content.onReceive(NotificationCenter.default.publisher(for: Self.note)) { n in
                guard let id = n.object as? String else { return }
                withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo(id, anchor: .center) }
            }
        }
        #else
        content
        #endif
    }
}

/// 開発用：ムービーの撮影の見本で、遊ぶ画面の答えの欄に 1 文字ずつ入れて「答える」を押す（リリース版では何もしない）。
/// 知らせの中身は「謎の ID|入れる言葉」
struct DemoTyping: ViewModifier {
    static var note: Notification.Name { Notification.Name("NazoMovieType") }
    var id: String
    @Binding var text: String
    var submit: () -> Void

    func body(content: Content) -> some View {
        #if DEBUG
        content.onReceive(NotificationCenter.default.publisher(for: Self.note)) { n in
            guard let s = n.object as? String, let bar = s.firstIndex(of: "|"), String(s[..<bar]) == id else { return }
            let word = String(s[s.index(after: bar)...])
            Task { @MainActor in
                text = ""
                for ch in word {
                    try? await Task.sleep(for: .milliseconds(260))
                    text.append(ch)
                }
                try? await Task.sleep(for: .milliseconds(700))
                submit()
            }
        }
        #else
        content
        #endif
    }
}

#if DEBUG

/// 開発用：作り方ムービーの映像を撮るための、自動で進む見本。
/// 起動の引数 `-NazoMovie <場面>` で、撮影用のコースを作って作る手順の画面を開き、文字を 1 文字ずつ入れていく。
/// 場面：question（問題と答え）・keyword（キーワード）・pick（文字をえらぶ）・paper（問題用紙）・finale（最後の謎）
/// シミュレーターで `xcrun simctl io booted recordVideo` と合わせて使う。リリース版には入らない
/// 撮影の見本の、画面をまたぐ状態
@MainActor @Observable
final class MovieDemoState {
    static let shared = MovieDemoState()
    /// 置く見本で、もう置いたか
    var placed = false
}

@MainActor
enum MovieDemo {
    /// 遊ぶ画面の見本の場面
    static let playScenes: Set<String> = ["room", "solve", "paper", "finale", "full"]
    static var playScene: String? { scene.flatMap { playScenes.contains($0) ? $0 : nil } }

    /// 遊ぶ画面で、カメラの代わりに映す 3D の部屋の動き
    static var roomShot: DemoRoomView.Shot {
        switch playScene {
        case "room": .look
        case "solve": .approach
        case "full": .tour
        default: .idle
        }
    }

    /// 遊ぶ画面の見本：謎を開いて答える
    static func runPlay(_ vm: PlayViewModel) async {
        guard let scene = playScene else { return }
        let c = vm.course
        let turn = c.turns[0]
        let words = turn.keywordQuestions
        func quietly(_ id: String, _ text: String) async {
            vm.answer(id, text: text)
            try? await Task.sleep(for: .milliseconds(250))
            vm.closeCorrect()
            try? await Task.sleep(for: .milliseconds(150))
        }
        try? await Task.sleep(for: .seconds(0.8))
        /// 答えの欄に 1 文字ずつ入れて「答える」を押し、終わるまで待つ
        func typeAnswer(_ id: String, _ text: String) async {
            NotificationCenter.default.post(name: DemoTyping.note, object: "\(id)|\(text)")
            try? await Task.sleep(for: .milliseconds(260 * text.count + 900))
        }
        /// 問題用紙のマスに、解いた答えを 1 文字ずつ書く
        func writeSheet() async {
            for q in words {
                var s = ""
                for ch in q.answers.first ?? "" {
                    s.append(ch)
                    vm.setSheetEntry(s, turn: turn.id, question: q.id)
                    try? await Task.sleep(for: .milliseconds(180))
                }
                try? await Task.sleep(for: .milliseconds(350))
            }
        }
        func mark(_ label: String) { print("NazoMovieMark \(label) \(Date().timeIntervalSince1970)") }
        switch scene {
        case "solve":
            try? await Task.sleep(for: .seconds(2.4))
            guard let q = words.first else { return }
            vm.open(.question(q.id))
            try? await Task.sleep(for: .seconds(1.6))
            await typeAnswer(q.id, q.answers.first ?? "")
        case "paper":
            for q in words { await quietly(q.id, q.answers.first ?? "") }
            try? await Task.sleep(for: .seconds(1.5))
            vm.open(.question(turn.id))
            try? await Task.sleep(for: .seconds(1.2))
            await writeSheet()
            try? await Task.sleep(for: .seconds(1.2))
            await typeAnswer(turn.id, turn.answers.first ?? "")
        case "finale":
            for q in words { await quietly(q.id, q.answers.first ?? "") }
            await quietly(turn.id, turn.answers.first ?? "")
            try? await Task.sleep(for: .seconds(1.5))
            vm.open(.question(c.finale.id))
            try? await Task.sleep(for: .seconds(1.6))
            await typeAnswer(c.finale.id, c.finale.answers.first ?? "")
        case "full":
            // はじめから遊ぶ：見回す → 光ごとに近づいて謎を開き、答える → 問題用紙 → 天井 → 大謎 → 脱出
            mark("look")
            try? await Task.sleep(for: .seconds(4.6))
            for (i, q) in words.enumerated() {
                mark("q\(i + 1)")
                NotificationCenter.default.post(name: DemoRoomView.cameraNote, object: i)
                try? await Task.sleep(for: .seconds(2.5))
                vm.open(.question(q.id))
                try? await Task.sleep(for: .seconds(1.5))
                await typeAnswer(q.id, q.answers.first ?? "")
                try? await Task.sleep(for: .seconds(1.6))
                vm.closeCorrect()
                vm.sheet = nil
                try? await Task.sleep(for: .seconds(0.6))
            }
            mark("paper")
            vm.open(.question(turn.id))
            try? await Task.sleep(for: .seconds(1.2))
            await writeSheet()
            // 矢印の行に「つなげろ」が出たのを読む
            try? await Task.sleep(for: .seconds(2.2))
            vm.sheet = nil
            try? await Task.sleep(for: .seconds(0.5))
            mark("pen")
            // 空中ペンで、小問の場所を順に結ぶ → N
            NotificationCenter.default.post(name: DemoRoomView.drawNote, object: nil)
            // 結び終わって、N の形をしばらく見る
            try? await Task.sleep(for: .seconds(8.5))
            mark("turn")
            vm.open(.question(turn.id))
            try? await Task.sleep(for: .seconds(1.4))
            await typeAnswer(turn.id, turn.answers.first ?? "")
            try? await Task.sleep(for: .seconds(1.6))
            vm.closeCorrect()
            vm.sheet = nil
            try? await Task.sleep(for: .seconds(1.0))
            mark("finale")
            vm.open(.question(c.finale.id))
            try? await Task.sleep(for: .seconds(1.5))
            await typeAnswer(c.finale.id, c.finale.answers.first ?? "")
            mark("end")
        default:
            break
        }
    }
    static var scene: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-NazoMovie"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static let words = ["きぼう", "えんぴつ", "かがみ", "きいろ"]
    static let keyword = "うえみろ"
    static let prompts = ["未来への のぞみ を ひらがな 3 文字で", "黒い しんで 字を書く道具は？", "自分の顔を うつす物は？", "バナナの皮の色は？"]

    /// はじめから遊ぶ見本：小問の答えをつなぐと「つなげろ」→ 空中ペンで小問の場所を結ぶと N → ターンの答え N → 大謎
    static let fullWords = ["つくえ", "さかな", "かげ", "きいろ"]
    static let fullKeyword = "つなげろ"
    static let fullPrompts = ["勉強するときに使う 台は？", "海や川を 泳ぐ 生き物は？", "光が当たると 足元にできる 黒いものは？", "バナナの皮の色は？"]

    /// 撮影用のコース
    static func course(_ scene: String) -> Course {
        var c = CourseStore.newCourse(id: "movie-demo")
        c.title = "おじいちゃんの宝箱"
        c.story = "おじいちゃんが部屋のどこかに宝箱の鍵を隠した。謎を解いて、宝箱を開けよう。"
        if scene == "full" {
            _ = c.setTurnWord("t_1", fullKeyword)
            for (i, q) in c.turns[0].keywordQuestions.enumerated() where i < fullWords.count {
                guard let qi = c.turns[0].questions.firstIndex(where: { $0.id == q.id }) else { continue }
                c.turns[0].questions[qi].title = "小問\(i + 1)"
                c.turns[0].questions[qi].prompt = Prompt(text: fullPrompts[i])
                c.turns[0].questions[qi].answers = [fullWords[i]]
            }
            c.fitJoinPicks()
            c.turns[0].answers = ["N"]
            c.turns[0].promptBelow = "出てきた言葉の とおりにやってみよう。アルファベットは？"
            // ★仮：大謎の中身（N の次に解く謎）
            c.finale.prompt = Prompt(text: "N が さす 方角は？（ひらがな 2 文字）")
            c.finale.answers = ["きた"]
            c.places.append(Place(id: "p_final", label: "部屋のまん中", mode: .hand))
            c.finale.place = "p_final"
            return c
        }
        if scene == "keyword" { return c }
        if scene == "place" {
            // 1 問目を書き終えて、置くところ
            _ = c.setTurnWord("t_1", keyword)
            if let q = c.turns[0].keywordQuestions.first, let qi = c.turns[0].questions.firstIndex(where: { $0.id == q.id }) {
                c.turns[0].questions[qi].title = "小問1"
                c.turns[0].questions[qi].prompt = Prompt(text: prompts[0])
                c.turns[0].questions[qi].answers = [words[0]]
            }
            return c
        }
        if scene == "pick" {
            // つなぎ方を選ぶ前：小問の答えはそろっている
            var t = c.turns[0]
            t.questions = words.enumerated().map { i, w in
                Question(id: "q_\(i + 1)", title: "小問\(i + 1)", prompt: Prompt(text: prompts[i]), answers: [w], hints: [])
            }
            t.join = JoinRule([])
            t.answers = []
            c.turns[0] = t
            return c
        }
        _ = c.setTurnWord("t_1", keyword)
        for (i, q) in c.turns[0].keywordQuestions.enumerated() where i < words.count {
            guard let qi = c.turns[0].questions.firstIndex(where: { $0.id == q.id }) else { continue }
            c.turns[0].questions[qi].title = "小問\(i + 1)"
            if scene == "question" && i == 0 {
                c.turns[0].questions[qi].prompt = Prompt(text: "")
                c.turns[0].questions[qi].answers = []
            } else {
                c.turns[0].questions[qi].prompt = Prompt(text: prompts[i])
                c.turns[0].questions[qi].answers = [words[i]]
            }
        }
        c.fitJoinPicks()
        if scene == "paper" { c.turns[0].answers = [] } else { c.turns[0].answers = ["てんじょう"] }
        if scene == "finale" {
            c.finale.prompt = Prompt(text: "")
            c.finale.answers = []
        }
        if playScenes.contains(scene) {
            // 遊ぶ見本：全部書き終えたコース
            c.turns[0].answers = ["てんじょう"]
            c.finale.prompt = Prompt(text: "天井で見つけた ことばは？")
            c.finale.answers = ["だっしゅつ"]
            // 大謎は、置き場所があると全部のターンのあとに出る
            c.places.append(Place(id: "p_final", label: "天井の下", mode: .hand))
            c.finale.place = "p_final"
        }
        return c
    }

    /// はじめに開くページ
    static func startPage(_ scene: String, course c: Course) -> WizardPage? {
        switch scene {
        case "question": c.turns.first?.keywordQuestions.first.map { .question($0.id, .prompt) }
        case "keyword": .turnWord("t_1")
        case "pick": .join("t_1")
        case "paper": .turnAnswer("t_1")
        case "finale": .finale(.prompt)
        case "place": c.turns.first?.keywordQuestions.first.map { .place($0.id) }
        default: nil
        }
    }

    /// 少し待ってから、入れていく
    /// focus：書く欄にキーボードを出す（人が書くときと同じように、その欄まで画面が動く）
    static func run(_ scene: String, model: EditorModel, focus: (StepField?) -> Void) async {
        try? await Task.sleep(for: .seconds(1.5))
        switch scene {
        case "keyword":
            focus(.answer)
        case "question":
            guard let id = model.course.turns.first?.keywordQuestions.first?.id else { return }
            focus(.prompt)
            try? await Task.sleep(for: .seconds(0.6))
            await type(prompts[0]) { s in model.update { c in c.setQuestion(id) { $0.prompt.text = s } } }
            try? await Task.sleep(for: .seconds(0.6))
            focus(nil)
            await scrollToAnswer()
            focus(.answer)
            try? await Task.sleep(for: .seconds(0.8))
            await type(words[0]) { s in model.update { c in c.setQuestion(id) { $0.answers = [s] } } }

        case "pick":
            // き ぼ [う]・[え] ん ぴ つ・か が [み]・き い [ろ]
            let picks = [(1, 3), (2, 1), (3, 3), (4, 3)]
            for (q, i) in picks {
                try? await Task.sleep(for: .seconds(0.9))
                model.update { c in
                    c.turns[0].join.picks.append(JoinPick(question: "q_\(q)", index: i))
                    c.turns[0].answers = [String(c.turns[0].join.picks.compactMap { p in
                        c.question(p.question).flatMap { try? Answers.pick(from: $0, index: p.index) }
                    })]
                }
            }
        case "paper":
            await scrollToAnswer()
            focus(.answer)
            try? await Task.sleep(for: .seconds(0.8))
            await type("てんじょう") { s in model.update { $0.turns[0].answers = [s] } }

        case "finale":
            focus(.prompt)
            try? await Task.sleep(for: .seconds(0.6))
            await type("天井で見つけた ことばは？") { s in model.update { $0.finale.prompt.text = s } }
            try? await Task.sleep(for: .seconds(0.6))
            focus(nil)
            await scrollToAnswer()
            focus(.answer)
            try? await Task.sleep(for: .seconds(0.8))
            await type("だっしゅつ") { s in model.update { $0.finale.answers = [s] } }

        default:
            break
        }
    }

    /// 書く欄まで画面を動かす
    static func scrollToAnswer() async {
        NotificationCenter.default.post(name: DemoScrollable<EmptyView>.note, object: DemoScrollable<EmptyView>.answerID)
        try? await Task.sleep(for: .seconds(0.7))
    }

    /// 1 文字ずつ入れる
    static func type(_ text: String, set: (String) -> Void) async {
        var s = ""
        for ch in text {
            s.append(ch)
            set(s)
            try? await Task.sleep(for: .milliseconds(110))
        }
    }
}

private extension Course {
    mutating func setQuestion(_ id: String, _ change: (inout Question) -> Void) {
        for ti in turns.indices {
            if let qi = turns[ti].questions.firstIndex(where: { $0.id == id }) { change(&turns[ti].questions[qi]) }
        }
    }
}
#endif
