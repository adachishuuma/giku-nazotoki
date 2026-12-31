import Foundation
import Testing
@testable import NazoCore

@Suite("次にやること")
struct NextStepTests {
    @Test("小問 → ターンの答え → 大謎の順に進み、脱出したら終わり")
    func order() {
        var c = miniCourse(gimmicks: [])
        c.turns[0].questions[1].appearsWhen = nil
        c.finale.place = "p3"
        var p = Player(c)
        p.send(.start)
        #expect(p.engine.nextStep(in: p.state)?.id == "q1")
        p.send(.answer(id: "q1", text: "あいう"))
        #expect(p.engine.nextStep(in: p.state)?.id == "q2")
        p.send(.answer(id: "q2", text: "かきく"))
        #expect(p.engine.nextStep(in: p.state)?.kind == .gate)
        p.send(.answer(id: "t1", text: "あ"))
        #expect(p.engine.nextStep(in: p.state)?.kind == .finale)
        p.send(.answer(id: "qf", text: "おわり"))
        #expect(p.state.cleared)
        #expect(p.engine.nextStep(in: p.state) == nil)
    }

    @Test("後ろの謎を先に解いても、残っている前の謎を案内する")
    func outOfOrder() {
        var c = miniCourse(gimmicks: [])
        c.turns[0].questions[1].appearsWhen = nil
        var p = Player(c)
        p.send(.start)
        p.send(.answer(id: "q2", text: "かきく"))
        #expect(p.engine.nextStep(in: p.state)?.id == "q1")
    }

    @Test("動かせる仕掛けの謎は順番どおり、カギがまだない宝箱は後に回す")
    func locked() {
        var c = miniCourse(gimmicks: [], flags: [])
        c.turns[0].questions[1].appearsWhen = nil
        c.setReveal(Reveal(.look), for: "q1")
        var p = Player(c)
        p.send(.start)
        #expect(p.engine.nextStep(in: p.state)?.id == "q1")
        #expect(p.engine.nextStep(in: p.state)?.status == .gimmick)

        c.setReveal(Reveal(.keyChest, keyFrom: ["q2"]), for: "q1")
        p = Player(c)
        p.send(.start)
        #expect(p.engine.nextStep(in: p.state)?.id == "q2")
        p.send(.answer(id: "q2", text: "かきく"))
        #expect(p.engine.nextStep(in: p.state)?.id == "q1")
    }
}
