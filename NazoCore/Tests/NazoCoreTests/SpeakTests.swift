import Foundation
import Testing
@testable import NazoCore

@Suite("拡声器：持って言葉を唱えると、何かが起きる")
struct SpeakTests {
    private func course(spoken id: String) -> Course {
        var c = miniCourse(gimmicks: [], flags: [])
        c.turns[0].questions[0].kind = .solve
        c.turns[0].questions[1].appearsWhen = nil
        c.setSpoken(true, for: id)
        return c
    }

    private func gimmick(_ words: [String], _ conditions: [Condition] = []) -> Gimmick {
        Gimmick(id: "g", title: "", trigger: .speak(words: words), conditions: conditions, actions: [.message(text: "ok")])
    }

    // MARK: 言葉の比べ方

    static let same: [(String, String)] = [
        ("ひらけごま", "ひらけごま"), ("ひらけごま", "ひらけ、ゴマ！"), ("ひらけごま", "開けゴマ"), ("開けゴマ", "ひらけごま"),
        ("ひらけごま", "えーと ひらけごま って言うんだ"), ("オープン", "おーぷん"), ("Open", "ｏｐｅｎ"),
        ("たいよう", "太陽"), ("ひらけごま", "ひらけごな"), ("東京タワー", "とうきょうたわー"),
    ]
    static let different: [(String, String)] = [
        ("ひらけごま", "とじろごま"), ("ひらけごま", "ひらけ"), ("ひらけごま", ""), ("さくら", "さくや"),
        ("", "なんでも"), ("、。", "なんでも"), ("たいよう", "月"), ("ひらけごま", "閉じろごま"), ("ひらけごま", "今日は雨が降る"),
    ]

    @Test("書き方のゆれと、長い言葉の少しの聞きまちがいは合う", arguments: 0..<same.count)
    func hit(i: Int) {
        #expect(SpokenWords.matches([Self.same[i].0], heard: [Self.same[i].1]), "\(Self.same[i])")
    }

    @Test("ちがう言葉・途中まで・空は合わない", arguments: 0..<different.count)
    func miss(i: Int) {
        #expect(!SpokenWords.matches([Self.different[i].0], heard: [Self.different[i].1]), "\(Self.different[i])")
    }

    static let single: [(String, String, Bool)] = [
        ("N", "エヌ", true), ("N", "n", true), ("N", "Ｎ", true), ("N", "答えは N", true), ("N", "Next", false), ("N", "犬", false),
        ("A", "エー", true), ("A", "え", false), ("C", "シー", true), ("C", "し", false), ("R", "アール", true), ("I", "愛", true),
        ("7", "なな", true), ("7", "七", true), ("7", "17", false), ("Z", "ゼット", true), ("ほ", "ほ", true), ("ほ", "ほしい", false),
    ]

    @Test("1 文字だけの答えは、その文字だけを言ったときに合う", arguments: 0..<single.count)
    func singleLetter(i: Int) {
        let (word, text, ok) = Self.single[i]
        #expect(SpokenWords.matches([word], heard: [text]) == ok, "\(word) / \(text)")
    }

    @Test("言葉も認識の候補も、どれか 1 つが合えばよい")
    func anyOf() {
        #expect(SpokenWords.matches(["ひらけごま", "オープン"], heard: ["あー", "オープン"]))
        #expect(!SpokenWords.matches([], heard: ["オープン"]))
    }

    @Test("入力欄は、区切りを書いている途中でも消えない")
    func splitJoin() {
        #expect(SpokenWords.join(SpokenWords.split("ひらけごま、")) == "ひらけごま、")
        #expect(SpokenWords.split("あ,い、う") == ["あ", "い", "う"])
        #expect(SpokenWords.usable(["ひらけごま", " ", "。"]) == ["ひらけごま"])
    }

    // MARK: 謎の答えを叫ぶ

    @Test("叫んで答える小問：正解を叫ぶと、文字で答えたのと同じように解ける")
    func question() throws {
        let c = course(spoken: "q2")
        #expect(c.isSpoken("q2") && !c.isSpoken("q1"))
        #expect(c.toolsInUse == [.megaphone])
        #expect(try CourseIO.decodeCourse(CourseIO.encode(c)) == c)
        var p = Player(c), typed = Player(c)
        p.send(.start)
        typed.send(.start)
        #expect(p.state.has(ToolKind.megaphone.itemID))
        #expect(p.engine.spokenWords(in: p.state) == ["かきく"])
        #expect(!p.engine.hears(["こんにちは"], in: p.state) && p.engine.hears(["カキク"], in: p.state))
        p.send(.speak(texts: ["こんにちは"]))
        #expect(p.lastOutputs.isEmpty && !p.state.isSolved("q2") && p.state.mistakes == 0)
        p.send(.speak(texts: ["えっと カキク！"]))
        typed.send(.answer(id: "q2", text: "かきく"))
        #expect(p.state.isSolved("q2") && p.state == typed.state && p.lastOutputs == typed.lastOutputs)
        // 解いたあとは、もう待たない
        #expect(!p.engine.hears(["かきく"], in: p.state))
    }

    @Test("叫ぶ設定のない謎や、まだ出ていない謎は、叫んでも解けない")
    func notYet() {
        var p = Player(course(spoken: "q2"))
        p.send(.start)
        p.send(.speak(texts: ["あいう"]))
        #expect(!p.state.isSolved("q1"))
        var c = course(spoken: "q2")
        c.turns[0].questions[1].appearsWhen = "f"
        c.flags = ["f"]
        var h = Player(c)
        h.send(.start)
        h.send(.speak(texts: ["かきく"]))
        #expect(!h.state.isSolved("q2") && !h.engine.hears(["かきく"], in: h.state))
    }

    @Test("ターンの答えも大謎も叫べる")
    func turnAndFinale() throws {
        var c = course(spoken: "q2")
        let turn = c.turns[0].id
        c.setSpoken(true, for: turn)
        c.setSpoken(true, for: c.finale.id)
        c.finale.place = "p3"
        var p = Player(c)
        p.send(.start)
        p.send(.speak(texts: [try #require(c.turns[0].answers.first)]))
        #expect(p.state.isSolved(turn))
        p.send(.speak(texts: [try #require(c.finale.answers.first)]))
        #expect(p.state.cleared)
        // やめると、拡声器も消える
        for id in ["q2", turn, c.finale.id] { c.setSpoken(false, for: id) }
        #expect(c.item(ToolKind.megaphone.itemID) == nil && c.toolsInUse.isEmpty)
    }

    @Test("拡声器は、ちがう言葉でも、場所に使っても、まちがいに数えない")
    func free() {
        var p = Player(course(spoken: "q2"))
        p.send(.start)
        for _ in 0..<5 {
            p.send(.speak(texts: ["ちがう言葉"]))
            p.send(.use(item: ToolKind.megaphone.itemID, target: "p2"))
        }
        #expect((p.state.wrongUses ?? 0) == 0 && p.state.gameOver != true)
    }

    @Test("なくした出し方で隠れたままの謎は、作り直すと最初から出る")
    func removedStyle() {
        var c = course(spoken: "q2")
        c.gimmicks.append(Gimmick(id: "show:q2", title: "", trigger: .use(item: "tool:magnifier", target: "p2"), actions: [.setFlag(flag: "show:q2", value: true)]))
        c.flags.append("show:q2")
        c.turns[0].questions[1].appearsWhen = "show:q2"
        c.refreshReveals()
        #expect(c.question("q2")?.appearsWhen == nil && c.gimmick("show:q2") == nil)
    }

    // MARK: 謎の出し方

    @Test("唱えると謎が出る。続けて、正解を叫んで解ける")
    func reveal() throws {
        var c = course(spoken: "q2")
        let r = Reveal(.megaphone, words: ["ひらけごま", "オープン"])
        c.setReveal(r, for: "q2")
        #expect(c.reveal(of: "q2") == r)
        let before = c
        c.refreshReveals()
        #expect(c.reveal(of: "q2") == before.reveal(of: "q2") && c.isSpoken("q2"))
        #expect(try CourseIO.decodeCourse(CourseIO.encode(c)) == c)
        var p = Player(c)
        p.send(.start)
        #expect(p.engine.guides(in: p.state).contains { $0.place == "p2" })
        // 出る前は、正解を叫んでも解けない
        p.send(.speak(texts: ["かきく"]))
        #expect(!p.state.isSolved("q2"))
        p.send(.speak(texts: ["開けゴマ"]))
        #expect(p.engine.isAvailable("q2", in: p.state) && !p.state.isSolved("q2"))
        #expect(p.engine.spokenWords(in: p.state) == ["かきく"])
        p.send(.speak(texts: ["かきく"]))
        #expect(p.state.isSolved("q2"))
    }

    @Test("「場所を映しながら」なら、その場所を見ているときだけ謎が出る")
    func revealFacing() {
        var c = course(spoken: "q1")
        c.setReveal(Reveal(.megaphone, facing: true), for: "q2")
        #expect(c.reveal(of: "q2")?.facing == true)
        var p = Player(c)
        p.send(.start)
        p.send(.speak(texts: ["ひらけごま"]), Sensors(lookingAt: "p1"))
        #expect(!p.engine.isAvailable("q2", in: p.state))
        p.send(.speak(texts: ["ひらけごま"]), Sensors(lookingAt: "p2"))
        #expect(p.engine.isAvailable("q2", in: p.state))
    }

    // MARK: 自分で作る仕掛け

    @Test("決めた順番で唱える仕掛けも作れる。使うコースでは拡声器を持って始まる")
    func sequence() {
        let steps: [Trigger] = [.speak(words: ["ひがし"]), .speak(words: ["にしかぜ"])]
        var c = miniCourse(gimmicks: [Gimmick(id: "g", title: "", trigger: steps[0], memory: .sequence(steps: steps, resetOnMiss: true),
                                              actions: [.message(text: "ok")])])
        c.refreshTools()
        #expect(c.toolsInUse == [.megaphone])
        var p = Player(c)
        p.send(.start)
        #expect(p.engine.spokenWords(in: p.state) == ["ひがし", "にしかぜ"])
        p.send(.speak(texts: ["にしかぜ"]))
        #expect(p.lastActions.isEmpty)
        p.send(.speak(texts: ["ひがし"]))
        p.send(.speak(texts: ["にしかぜ"]))
        #expect(p.lastActions == [.message(text: "ok")])
    }

    @Test("見ている場所を条件にできる。作る画面の「試す」でも動く")
    func facing() {
        let g = gimmick(["ひらけごま"], [.lookingAt(target: "p2")])
        let c = miniCourse(gimmicks: [g])
        var p = Player(c)
        p.send(.speak(texts: ["ひらけごま"]), Sensors(lookingAt: "p1"))
        #expect(p.lastActions.isEmpty)
        p.send(.speak(texts: ["ひらけごま"]), Sensors(lookingAt: "p2"))
        #expect(p.lastActions == [.message(text: "ok")])
        #expect(GimmickTester.run(g, in: c).fired)
    }

    // MARK: 検証

    @Test("仕掛けに言葉がなければエラー、短ければ注意")
    func validation() {
        func count(_ words: [String]) -> [Int] {
            let r = Validator.validate(miniCourse(gimmicks: [gimmick(words)]))
            return [r.errors, r.warnings].map { $0.filter { $0.message.contains("唱える言葉") }.count }
        }
        #expect(count([]) == [1, 0])
        #expect(count(["", "、"]) == [1, 0])
        #expect(count(["いぬ"]) == [0, 1])
        #expect(count(["ひらけごま", ""]) == [0, 0])
    }

    @Test("叫んで答える謎の正解が短ければ注意")
    func shortAnswer() {
        var c = course(spoken: "q2")
        func warned() -> Bool { Validator.validate(c).warnings.contains { $0.message.contains("叫んで答えます") } }
        #expect(!warned())
        c.turns[0].questions[1].answers = ["N"]
        #expect(!warned())
        c.turns[0].questions[1].answers = ["いぬ"]
        #expect(warned())
    }
}
