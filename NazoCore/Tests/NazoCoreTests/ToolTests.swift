import Foundation
import Testing
@testable import NazoCore

@Suite("道具：持って場所に使うと、謎が出る・光を結べる")
struct ToolTests {
    private func course() -> Course {
        var c = miniCourse(gimmicks: [], flags: [])
        c.turns[0].questions[0].kind = .solve
        c.turns[0].questions[1].appearsWhen = nil
        c.turns[0].questions.append(Question(id: "q3", title: "小問C", prompt: Prompt(text: "?"), answers: ["え"], place: "p3"))
        return c
    }

    @Test("道具の出し方は、はじめから持っている道具を使うと謎が出る。道具はなくならない", arguments: RevealStyle.allCases.filter { $0.tool?.usedOnPlace == true })
    func revealByTool(style: RevealStyle) throws {
        let tool = try #require(style.tool)
        var c = course()
        let base = Validator.validate(c).errors.map(\.message)
        c.setReveal(Reveal(style), for: "q2")
        #expect(c.reveal(of: "q2")?.style == style)
        #expect(c.toolsInUse == [tool])
        #expect(c.item(tool.itemID) != nil)
        #expect(Validator.validate(c).errors.map(\.message) == base)
        var p = Player(c)
        p.send(.start)
        #expect(p.state.inventory.contains(tool.itemID))
        #expect(!p.engine.isAvailable("q2", in: p.state))
        #expect(p.engine.useTargets(of: tool.itemID, in: p.state) == ["p2"])
        p.send(tool == .clock ? .clockSet(target: "p2", hours: ClockSetting().hours) : .use(item: tool.itemID, target: "p2"))
        #expect(p.engine.isAvailable("q2", in: p.state))
        #expect(p.state.inventory.contains(tool.itemID))
    }

    @Test("ブラックライトで出す謎は、紫の光の効果を出す")
    func blacklightEffect() throws {
        var c = course()
        c.setReveal(Reveal(.blacklight), for: "q2")
        let g = try #require(c.gimmick("show:q2"))
        #expect(g.actions.contains(.effect(effect: .blacklight, place: "p2")))
        c.setReveal(Reveal(.mirror), for: "q2")
        #expect(c.gimmick("show:q2")?.actions.contains(.effect(effect: .blacklight, place: "p2")) == false)
        // JSON でも読み書きできる
        let data = try JSONEncoder().encode(Action.effect(effect: .blacklight, place: "p2"))
        #expect(try JSONDecoder().decode(Action.self, from: data) == .effect(effect: .blacklight, place: "p2"))
    }

    @Test("道具を 1 つでも使うと、全部はじめから持つ。使わなくなると消える")
    func allToolsHeld() {
        var c = course()
        c.setReveal(Reveal(.blacklight), for: "q3")
        #expect(c.toolsInUse == [.blacklight])
        for t in ToolKind.allCases {
            #expect(c.item(t.itemID) != nil && c.gimmick("tool:\(t.rawValue):start") != nil)
        }
        var p = Player(c)
        p.send(.start)
        #expect(Set(p.state.inventory) == Set(ToolKind.allCases.map(\.itemID)))
        c.setReveal(nil, for: "q3")
        // 空中ペンは、いつでも使える道具なので残る
        #expect(c.items.compactMap { ToolKind(itemID: $0.id) } == [.airPen])
        #expect(c.gimmicks.filter { $0.id.hasPrefix("tool:") }.map(\.id) == ["tool:airPen:start"])
    }

    @Test("空中ペンは、どこに使っても、まちがいに数えない")
    func penIsFree() {
        var c = course()
        c.refreshReveals()
        var p = Player(c)
        p.send(.start)
        #expect(p.state.inventory.contains(ToolKind.airPen.itemID))
        for _ in 0..<5 { p.send(.use(item: ToolKind.airPen.itemID, target: "p2")) }
        #expect((p.state.wrongUses ?? 0) == 0 && p.state.gameOver != true)
    }

    @Test("空中ペンで光を結ぶ。ペンははじめから持っている")
    func airPen() {
        var c = course()
        c.setTrail(Trail(order: ["q1", "q2", "q3"], pen: true))
        #expect(c.trail?.pen == true)
        #expect(c.toolsInUse == [.airPen])
        var p = Player(c)
        p.send(.start)
        #expect(p.state.inventory.contains("tool:airPen"))
        for q in c.turns[0].questions { p.send(.answer(id: q.id, text: q.answers[0])) }
        #expect(p.engine.useTargets(of: "tool:airPen", in: p.state) == ["p1", "p2", "p3"])
        p.send(.use(item: "tool:airPen", target: "p1"))
        p.send(.use(item: "tool:airPen", target: "p2"))
        let out = p.send(.use(item: "tool:airPen", target: "p3"))
        #expect(out.contains { if case .action(.drawLines, _, _) = $0 { true } else { false } })
    }
}

@Suite("合わない使い方を 3 回するとゲームオーバー")
struct WrongUseTests {
    @Test("道具を合わない所に使うと数え、3 回でゲームオーバー。合う使い方は数えない")
    func gameOver() {
        var c = miniCourse(gimmicks: [], flags: [])
        c.turns[0].questions[0].kind = .solve
        c.turns[0].questions[1].appearsWhen = nil
        c.setReveal(Reveal(.blacklight), for: "q2")
        var p = Player(c)
        p.send(.start)
        p.send(.use(item: "tool:blacklight", target: "p1"))
        #expect(p.state.wrongUses == 1)
        #expect(p.lastOutputs.contains(.wrongUse(count: 1, limit: 3)))
        p.send(.use(item: "tool:blacklight", target: "p2"))  // 合う
        #expect(p.state.wrongUses == 1)
        p.send(.use(item: "tool:blacklight", target: "p2"))  // もう出たので何も起きない
        p.send(.use(item: "tool:blacklight", target: "p3"))
        #expect(p.state.gameOver == true)
        #expect(p.lastOutputs.contains(.gameOver))
        // ゲームオーバーのあとは何も受け付けない
        let before = p.state
        p.send(.answer(id: "q1", text: "あいう"))
        #expect(p.state == before)
    }
}
