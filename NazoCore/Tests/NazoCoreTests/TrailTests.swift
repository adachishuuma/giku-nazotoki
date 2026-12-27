import Foundation
import Testing
@testable import NazoCore

@Suite("大謎のひな形：場所を結ぶ")
struct TrailTests {
    /// 小問 3 つ（p1〜p3）を置いたコース
    private func course() -> Course {
        var c = miniCourse(gimmicks: [], flags: [])
        c.turns[0].questions[1].appearsWhen = nil
        c.turns[0].questions.append(Question(id: "q3", title: "小問C", prompt: Prompt(text: "?"), answers: ["え"], place: "p3"))
        return c
    }

    @Test("全部解いてから、決めた順にタップすると線が引かれる。まちがえると最初から")
    func connect() {
        var c = course()
        let ok = c.setTrail(Trail(order: ["q3", "q1", "q2"], close: true))
        #expect(ok)
        #expect(c.trail == Trail(order: ["q3", "q1", "q2"], close: true))
        var p = Player(c)
        p.send(.start)
        // まだ解いていない間は、タップしても数えない
        #expect(!p.engine.targets(in: p.state).tapGimmicks.contains("p3"))
        for q in c.turns[0].questions { p.send(.answer(id: q.id, text: q.answers[0])) }
        #expect(p.engine.targets(in: p.state).tapGimmicks == ["p1", "p2", "p3"])
        p.send(.tap(target: "p3"))
        p.send(.tap(target: "p2"))  // まちがい
        p.send(.tap(target: "p3"))
        p.send(.tap(target: "p1"))
        let out = p.send(.tap(target: "p2"))
        #expect(out.contains { if case .action(.drawLines(["p3", "p1", "p2"], true), _, _) = $0 { true } else { false } })
    }

    @Test("ターンの答え（つなげろ）が合ったら結べて、線の終わりに答えの文字が浮かぶ")
    func afterTurn() {
        var c = course()
        c.turns[0].answers = ["つなげろ"]
        c.setTrail(Trail(order: ["q1", "q2", "q3"], afterTurn: "t1", revealText: "ひかり"))
        #expect(c.trail?.afterTurn == "t1" && c.trail?.revealText == "ひかり")
        var p = Player(c)
        p.send(.start)
        // 小問を全部解いても、ターンの答えが合うまでは結べない
        for q in c.turns[0].questions { p.send(.answer(id: q.id, text: q.answers[0])) }
        #expect(!p.engine.targets(in: p.state).tapGimmicks.contains("p1"))
        p.send(.answer(id: "t1", text: "つなげろ"))
        #expect(p.engine.targets(in: p.state).tapGimmicks == ["p1", "p2", "p3"])
        for place in ["p1", "p2", "p3"] { p.send(.tap(target: place)) }
        #expect(p.state.visible.contains { $0.action == .showText(text: "ひかり", place: "p3", style: .glow) })
    }

    @Test("結ぶ数が足りない・同じ場所の小問は作らない。消すと外れる")
    func rules() {
        var c = course()
        let ok = c.setTrail(Trail(order: ["q1", "q2"]))
        #expect(!ok)
        #expect(c.trail == nil)
        c.setTrail(Trail(order: ["q1", "q2", "q3"]))
        c.removeQuestion("q3")
        #expect(c.trail == nil)
        // 同じ場所に 2 つあると、どちらも選べない
        var d = course()
        d.turns[0].questions[2].place = "p1"
        #expect(d.trailCandidates.map(\.id) == ["q2"])
    }
}
