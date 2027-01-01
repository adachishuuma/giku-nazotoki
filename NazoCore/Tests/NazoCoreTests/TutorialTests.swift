import Foundation
import Testing
@testable import NazoCore

@Suite("遊び方の練習のコース")
struct TutorialTests {
    @Test("小問 3 つ → つなげ → 空中ペンで結ぶ → V → 大謎 → 脱出 まで遊べる")
    func playThrough() {
        let c = Course.playTutorial()
        #expect(c.turns[0].clue == "つなげ")
        #expect(c.trail?.pen == true && c.trail?.order == ["q_1", "q_2", "q_3"])
        #expect(Answers.joinMatchesOfficial(c.turns[0]))
        #expect(Validator.validate(c).errors.isEmpty)
        var p = Player(c)
        p.send(.start)
        for (i, w) in Course.tutorialWords.enumerated() { p.send(.answer(id: "q_\(i + 1)", text: w)) }
        let pen = ToolKind.airPen.itemID
        #expect(p.state.inventory.contains(pen))
        for i in 1...3 { p.send(.use(item: pen, target: "p_\(i)")) }
        #expect(p.state.visible.contains { if case .drawLines(["p_1", "p_2", "p_3"], _) = $0.action { true } else { false } })
        p.send(.answer(id: "t_1", text: "Ｖ"))
        #expect(p.state.isSolved("t_1"))
        #expect(p.engine.isAvailable("q_final", in: p.state))
        p.send(.answer(id: "q_final", text: "つくえ"))
        #expect(p.state.cleared)
    }
}
