import Foundation
import Testing
@testable import NazoCore

@Suite("合言葉を先に決めて、小問をそれに合わせる")
struct TurnWordTests {
    private func blank(_ n: Int) -> Course {
        let qs = (1...n).map { Question(id: "q_\($0)", title: "小問\($0)", prompt: Prompt(text: ""), answers: []) }
        return Course(id: "x", title: "x", turns: [Turn(id: "t_1", title: "ターン1", questions: qs, join: JoinRule([]), answers: [])],
                      finale: Finale(id: "q_final", title: "大謎", prompt: Prompt(text: "?"), answers: ["お"]))
    }

    @Test("文字の数だけ小問をそろえ、答えに文字が入るとつなぎ方が合う")
    func word() {
        var c = blank(3)
        let ok = c.setTurnWord("t_1", "つなげろ")
        #expect(ok)
        #expect(c.turns[0].questions.count == 4)
        #expect(c.requiredLetter(for: "q_1") == "つ")
        #expect(c.requiredLetter(for: "q_4") == "ろ")
        let answers = ["くつ", "なす", "かげ", "ろうか"]
        for (i, a) in answers.enumerated() { c.turns[0].questions[i].answers = [a] }
        c.fitJoinPicks()
        #expect(c.turns[0].join.picks == [JoinPick(question: "q_1", index: 2), JoinPick(question: "q_2", index: 1),
                                          JoinPick(question: "q_3", index: 2), JoinPick(question: "q_4", index: 1)])
        #expect(Answers.joinMatchesOfficial(c.turns[0]))
    }

    @Test("短い合言葉にすると、まだ何も書いていない小問だけ減る。ひらがな以外・長すぎは決められない")
    func shrink() {
        var c = blank(4)
        c.turns[0].questions[3].prompt.text = "書いた"
        c.setTurnWord("t_1", "あい")
        #expect(c.turns[0].questions.map(\.id) == ["q_1", "q_2", "q_4"])
        let bad1 = c.setTurnWord("t_1", "ABC")
        let bad2 = c.setTurnWord("t_1", "あいうえおかき")
        #expect(!bad1 && !bad2)
    }

    @Test("ヒントの言葉は答えではない。言葉をヒントに光を結ぶと浮かぶ文字が、ターンの答え")
    func clueIsNotAnswer() throws {
        var c = blank(3)
        c.setTurnWord("t_1", "つなぐ")
        for (i, a) in ["つき", "なす", "ぐみ"].enumerated() {
            c.turns[0].questions[i].answers = [a]
            c.places.append(Place(id: "p\(i)", label: "場所\(i)", mode: .hand))
            c.turns[0].questions[i].place = "p\(i)"
        }
        c.fitJoinPicks()
        #expect(c.turns[0].clue == "つなぐ" && c.turns[0].answers.isEmpty)
        #expect(Answers.joinMatchesOfficial(c.turns[0]))
        c.turns[0].answers = ["ほし"]
        let set = c.setTrail(Trail(order: ["q_1", "q_2", "q_3"], pen: true, afterTurn: "t_1", revealText: "ほし"))
        #expect(set)
        #expect(c.trail?.afterTurn == "t_1")
        #expect(!Validator.validate(c).errors.contains { $0.message.contains("つなぎ方") })
        var p = Player(c)
        p.send(.start)
        for (i, a) in ["つき", "なす", "ぐみ"].enumerated() { p.send(.answer(id: "q_\(i + 1)", text: a)) }
        // ヒントの言葉を打っても、ターンは解けない
        p.send(.answer(id: "t_1", text: "つなぐ"))
        #expect(!p.state.isSolved("t_1"))
        // 空中ペンで光を結ぶと、答えの文字が浮かぶ
        let pen = ToolKind.airPen.itemID
        for i in 0..<3 { p.send(.use(item: pen, target: "p\(i)")) }
        #expect(p.state.visible.contains { $0.action == .showText(text: "ほし", place: "p2", style: .glow) })
        p.send(.answer(id: "t_1", text: "ほし"))
        #expect(p.state.isSolved("t_1"))
    }

    @Test("ターンの問題文は保存して読み直せる（前のデータは、なしで読める）")
    func turnPrompt() throws {
        var c = blank(2)
        c.turns[0].prompt = "線の先に、何が浮かぶ？"
        let data = try JSONEncoder().encode(c)
        let back = try JSONDecoder().decode(Course.self, from: data)
        #expect(back.turns[0].prompt == "線の先に、何が浮かぶ？")
        #expect(blank(1).turns[0].prompt == nil)
    }
}
