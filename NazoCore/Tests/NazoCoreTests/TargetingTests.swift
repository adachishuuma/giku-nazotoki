import Foundation
import Testing
@testable import NazoCore

@Suite("近くに並んだ謎から、反応する物を選ぶ")
struct TargetingTests {
    /// 宝箱 2 つを並べたコース
    private func twoChests(_ style: RevealStyle = .chest) -> Player {
        var c = miniCourse(gimmicks: [], flags: [])
        c.turns[0].questions[1].appearsWhen = nil
        let ok1 = c.setReveal(Reveal(style), for: "q1")
        #expect(ok1)
        let ok2 = c.setReveal(Reveal(style), for: "q2")
        #expect(ok2)
        var p = Player(c)
        p.send(.start)
        return p
    }

    @Test("宝箱が 2 つ重なっていても、1 つ目を解いたら 2 つ目が選ばれる")
    func chests() {
        var p = twoChests()
        func pick() -> String? {
            let t = p.engine.targets(in: p.state)
            return PlacePicker.pick(direct: ["p1", "p2"], near: [], now: t.tap, hints: t.hints)
        }
        #expect(p.engine.targets(in: p.state).tapGimmicks == ["p1", "p2"])
        #expect(pick() == "p1")
        p.send(.tap(target: "p1"))
        // 出てきた謎カードを開ける
        #expect(p.engine.targets(in: p.state).cards == ["p1"])
        #expect(pick() == "p1")
        p.send(.answer(id: "q1", text: "あいう"))
        #expect(pick() == "p2")
        p.send(.tap(target: "p2"))
        #expect(p.engine.isAvailable("q2", in: p.state))
    }

    @Test("こする・見つめるも、終わった場所は外れる")
    func rubAndLook() {
        var rub = twoChests(.rub)
        #expect(rub.engine.targets(in: rub.state).rub == ["p1", "p2"])
        rub.send(.rub(target: "p1", count: 3))
        #expect(rub.engine.targets(in: rub.state).rub == ["p2"])
        var look = twoChests(.look)
        look.send(.lookAt(target: "p1", seconds: 2))
        #expect(look.engine.targets(in: look.state).look == ["p2"])
    }

    @Test("カギの宝箱は、タップではことばだけ。カギを持つと使える場所になる")
    func keyChest() {
        var c = miniCourse(gimmicks: [], flags: [])
        c.turns[0].questions[1].appearsWhen = nil
        let ok3 = c.setReveal(Reveal(.keyChest, keyFrom: ["q1"]), for: "q2")
        #expect(ok3)
        var p = Player(c)
        p.send(.start)
        #expect(!p.engine.targets(in: p.state).tap.contains("p2"))
        #expect(p.engine.targets(in: p.state).hints == ["p2"])
        #expect(p.engine.useTargets(of: "key:q2", in: p.state).isEmpty)
        p.send(.answer(id: "q1", text: "あいう"))
        #expect(p.engine.useTargets(of: "key:q2", in: p.state) == ["p2"])
        #expect(p.engine.useTargets(of: "a", in: p.state).isEmpty)
    }

    @Test("集める仕掛けは、まだ集めていない場所だけ")
    func collect() {
        var p = Player(miniCourse(gimmicks: [Gimmick(id: "g", title: "", trigger: .tap(target: "p1"),
                                                      memory: .collect(targets: ["p1", "p3"]), actions: [.setFlag(flag: "g", value: true)])]))
        #expect(p.engine.targets(in: p.state).tapGimmicks == ["p1", "p3"])
        p.send(.tap(target: "p1"))
        #expect(p.engine.targets(in: p.state).tapGimmicks == ["p3"])
    }

    @Test("見つめる秒数と近づく距離を、場所ごとに返す。動き終わったら消える")
    func lookAndApproach() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "g1", title: "", trigger: .lookAt(target: "p1", seconds: 3), actions: [.setFlag(flag: "f", value: true)]),
            Gimmick(id: "g2", title: "", trigger: .lookAt(target: "p1", seconds: 2), actions: [.setFlag(flag: "g", value: true)]),
            Gimmick(id: "g3", title: "", trigger: .approach(target: "p2", distance: 0.5),
                    memory: .sequence(steps: [.approach(target: "p2", distance: 0.5), .approach(target: "p3", distance: 0.8)], resetOnMiss: false),
                    actions: [.setFlag(flag: "f", value: true)]),
        ]))
        let t = p.engine.targets(in: p.state)
        #expect(t.lookSeconds == ["p1": 2])
        #expect(t.approachDistance == ["p2": 0.5, "p3": 0.8])
        p.send(.lookAt(target: "p1", seconds: 2))
        #expect(p.engine.targets(in: p.state).lookSeconds == ["p1": 3])
    }

    @Test("指の下の物を先に、なければ近くの物を選ぶ")
    func pick() {
        #expect(PlacePicker.pick(direct: ["a"], near: ["b"], now: ["a", "b"]) == "a")
        #expect(PlacePicker.pick(direct: ["a"], near: ["b"], now: ["b"], hints: ["a"]) == "a")
        #expect(PlacePicker.pick(direct: ["a"], near: ["b"], now: ["b"]) == "b")
        #expect(PlacePicker.pick(direct: ["a"], near: ["b"], now: []) == "a")
        #expect(PlacePicker.pick(direct: [], near: [], now: ["a"]) == nil)
    }

    @Test("重なった物は順番に回る")
    func rotate() {
        #expect(PlacePicker.next(after: "a", in: ["a", "b", "c"]) == "b")
        #expect(PlacePicker.next(after: "c", in: ["a", "b", "c"]) == "a")
        #expect(PlacePicker.next(after: "a", in: []) == "a")
    }

    @Test("見ている物は、少しの差では変わらず、終わった物より反応する物を選ぶ")
    func look() {
        func look(_ a: [String: Double], _ now: Set<String>, _ cur: String?) -> String? {
            PlacePicker.look(angles: a, now: now, current: cur, keepWithin: 3)
        }
        #expect(look(["a": 4, "b": 3], ["a", "b"], "a") == "a")
        #expect(look(["a": 8, "b": 3], ["a", "b"], "a") == "b")
        #expect(look(["a": 1, "b": 6], ["b"], "a") == "b")
        #expect(look(["a": 1, "b": 6], [], nil) == "a")
        #expect(look([:], ["a"], "a") == nil)
    }
}
