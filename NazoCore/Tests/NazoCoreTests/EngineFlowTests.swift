import Testing
@testable import NazoCore

@Suite("M2 エンジンの処理の流れ")
struct EngineFlowTests {
    @Test("1 回だけの仕掛けは 2 回目は動かない")
    func once() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "g", title: "g", trigger: .tap(target: "p1"), actions: [.message(text: "1")], repeat: .once),
        ]))
        p.send(.tap(target: "p1"))
        #expect(p.lastActions == [.message(text: "1")])
        #expect(p.state.fired == ["g"])
        p.send(.tap(target: "p1"))
        #expect(p.lastActions.isEmpty)
    }

    @Test("結果が新しいできごとを起こして連鎖する（itemGot → flagSet → solved）")
    func chain() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "g1", title: "", trigger: .tap(target: "p1"), actions: [.give(item: "a")]),
            Gimmick(id: "g2", title: "", trigger: .itemGot(item: "a"), actions: [.setFlag(flag: "f", value: true)]),
            Gimmick(id: "g3", title: "", trigger: .flagSet(flag: "f"), actions: [.solve(question: "q1")]),
            Gimmick(id: "g4", title: "", trigger: .solved(.question("q1")), actions: [.message(text: "連鎖した")]),
        ]))
        p.send(.tap(target: "p1"))
        #expect(p.lastActions == [.give(item: "a"), .setFlag(flag: "f", value: true), .solve(question: "q1"), .message(text: "連鎖した")])
        #expect(p.state.isSolved("q1"))
    }

    @Test("連鎖は 16 段で止める")
    func chainLimit() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "g1", title: "", trigger: .flagSet(flag: "f"),
                    actions: [.setFlag(flag: "f", value: false), .setFlag(flag: "g", value: true)], repeat: .always),
            Gimmick(id: "g2", title: "", trigger: .flagSet(flag: "g"),
                    actions: [.setFlag(flag: "g", value: false), .setFlag(flag: "f", value: true)], repeat: .always),
            Gimmick(id: "start", title: "", trigger: .tap(target: "p1"), actions: [.setFlag(flag: "f", value: true)]),
        ]))
        p.send(.tap(target: "p1"))
        #expect(p.lastOutputs.last == .chainLimitReached)
        #expect(p.lastLog.contains { $0.contains("連鎖") })
    }

    @Test("条件はすべて満たすときだけ動く（AND）")
    func conditionsAnd() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "g", title: "", trigger: .tap(target: "p1"),
                    conditions: [.lookingAt(target: "p1"), .has(item: "a")], actions: [.message(text: "ok")], repeat: .always),
            Gimmick(id: "give", title: "", trigger: .tap(target: "p2"), actions: [.give(item: "a")]),
        ]))
        p.send(.tap(target: "p1"), Sensors(lookingAt: "p1"))
        #expect(p.lastActions.isEmpty)
        p.send(.tap(target: "p2"))
        p.send(.tap(target: "p1"), Sensors(lookingAt: "p2"))
        #expect(p.lastActions.isEmpty)
        p.send(.tap(target: "p1"), Sensors(lookingAt: "p1"))
        #expect(p.lastActions == [.message(text: "ok")])
    }

    @Test("出ていない小問には答えられない（appearsWhen）")
    func appearsWhen() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "g", title: "", trigger: .tap(target: "p1"), actions: [.setFlag(flag: "f", value: true)]),
        ]))
        p.send(.answer(id: "q2", text: "かきく"))
        #expect(p.lastOutputs.isEmpty)
        #expect(p.state.mistakes == 0)
        p.send(.tap(target: "p1"))
        p.send(.answer(id: "q2", text: "かきく"))
        #expect(p.state.isSolved("q2"))
    }

    @Test("ヒントを見た数を数える")
    func hints() {
        var p = Player(miniCourse(gimmicks: []))
        p.send(.hintUsed(question: "q1"))
        p.send(.hintUsed(question: "q1"))
        #expect(p.state.hintsUsed == 2)
    }

    @Test("脱出したあとはできごとを受け付けない")
    func afterClear() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "g", title: "", trigger: .tap(target: "p1"), actions: [.clear, .message(text: "x")], repeat: .always),
        ]))
        p.send(.tap(target: "p1"))
        #expect(p.state.cleared)
        p.send(.tap(target: "p1"))
        #expect(p.lastActions.isEmpty)
    }

    @Test("最後のターンの次は大謎の段階（currentTurn なし）")
    func lastTurn() {
        var p = Player(miniCourse(gimmicks: []))
        p.send(.answer(id: "t1", text: "あ"))
        #expect(p.state.currentTurn == nil)
    }
}
