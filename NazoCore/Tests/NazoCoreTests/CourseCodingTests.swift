import Foundation
import Testing
@testable import NazoCore

@Suite("M1 データ：読み書き")
struct CourseCodingTests {
    @Test("見本コースを読み込める")
    func loadSample() throws {
        let c = try CourseIO.loadSampleCourse()
        #expect(c.id == "sample-study")
        #expect(c.title == "消えた宝箱の鍵")
        #expect(c.timeLimitSec == 1200)
        #expect(c.places.count == 7)
        #expect(c.items.count == 4)
        #expect(c.turns.count == 2)
        #expect(c.gimmicks.count == 5)
        #expect(c.question("q_d")?.kind == .gimmick)
        #expect(c.question("q_final")?.answers == ["7", "なな"])
        #expect(c.place("p_under_desk")?.view?.maxAngleDeg == 40)
        #expect(c.gimmick("g_combine_key")?.trigger == .combine(items: ["i_star", "i_moon", "i_sun"], ordered: false))
    }

    @Test("見本コースを書いて読み直しても内容が変わらない")
    func roundTripSample() throws {
        let c = try CourseIO.loadSampleCourse()
        let data = try CourseIO.encode(c)
        let c2 = try CourseIO.decodeCourse(data)
        #expect(c == c2)
        // 2 回目に書いたものも同じ
        #expect(try CourseIO.encode(c2) == data)
    }

    @Test("すべての部品が読み書きできる")
    func roundTripAllParts() throws {
        let triggers: [Trigger] = [
            .start, .tap(target: "p"), .lookAt(target: "p", seconds: 2), .approach(target: "p", distance: 0.5),
            .peek(target: "p"), .rub(target: "p", count: 1), .pinch(target: "p"),
            .trace(target: "p", shape: "star"), .shake, .tilt(direction: .faceDown),
            .combine(items: ["a", "b"], ordered: true), .use(item: "a", target: "p"), .speak(words: ["ひらけごま", "オープン"]),
            .answer(question: "q", correct: true), .answer(question: "q", correct: nil),
            .solved(.question("q")), .solved(.turn("t")), .itemGot(item: "a"), .flagSet(flag: "f"),
            .timer(seconds: 5, from: "start"),
        ]
        let conditions: [Condition] = [
            .has(item: "a"), .notHas(item: "a"), .flag(flag: "f", value: false),
            .counter(counter: "c", op: .ge, value: 3), .solved(.turn("t")), .lookingAt(target: "p"),
            .near(target: "p", distance: 1), .phoneHeight(min: nil, max: 0.9), .inTurn(turn: "t"),
            .elapsed(op: .lt, seconds: 60), .anyOf([.lookingAt(target: "p"), .has(item: "a")]), .not(.has(item: "b")),
        ]
        let memories: [Memory] = [
            .count(n: 8), .sequence(steps: [.tap(target: "a"), .tap(target: "b")], resetOnMiss: true),
            .hold(seconds: 3), .collect(targets: ["a", "b"]), .slots(["p": "a"]), .pattern(["a", "b"]),
            .random(choices: ["x", "y"]),
        ]
        let actions: [Action] = [
            .show(place: "p", what: .item("a")), .show(place: "p", what: .question("q")),
            .show(place: "p", what: .model("chest")), .hide(place: "p", what: nil),
            .showText(text: "x", place: "p", style: .glow), .reveal(text: "x", place: "p"),
            .magnify(text: "x", place: "p"), .give(item: "a"), .take(item: "a"),
            .setFlag(flag: "f", value: true), .addCounter(counter: "c", value: 2), .solve(question: "q"),
            .openQuestion(question: "q"), .message(text: "m"), .effect(effect: .open, place: "p"),
            .sound(name: "s"), .haptic(style: .success), .drawLines(places: ["a", "b"], close: true),
            .nextTurn, .clear,
        ]
        let enc = CourseIO.makeEncoder()
        let dec = CourseIO.makeDecoder()
        #expect(try dec.decode([Trigger].self, from: enc.encode(triggers)) == triggers)
        #expect(try dec.decode([Condition].self, from: enc.encode(conditions)) == conditions)
        #expect(try dec.decode([Memory].self, from: enc.encode(memories)) == memories)
        #expect(try dec.decode([Action].self, from: enc.encode(actions)) == actions)
    }

    @Test("知らない部品は読み込みエラーになる")
    func unknownKind() {
        let json = Data(#"{"kind":"fly"}"#.utf8)
        #expect(throws: DecodingError.self) { try CourseIO.makeDecoder().decode(Trigger.self, from: json) }
    }

    @Test("遊びの状態を書いて読み直しても内容が変わらない")
    func roundTripState() throws {
        var s = GameState.initial(for: try CourseIO.loadSampleCourse(), startedAt: Date(timeIntervalSince1970: 1_800_000_000))
        s.solved = ["q_a"]
        s.inventory = ["i_star"]
        s.memoryState["g"] = MemoryState()
        s.visible = [VisibleEntry(action: .reveal(text: "12", place: "p_wall"), progress: 0.5)]
        #expect(try CourseIO.decodeState(CourseIO.encode(s)) == s)
    }

    @Test("なくした部品（息・伸ばす声）の仕掛けが残ったコースも、それだけ外して読める。隠れていた謎は最初から出る")
    func removedParts() throws {
        let ok = Gimmick(id: "g", title: "", trigger: .shake, actions: [.message(text: "ok")])
        var json = try #require(JSONSerialization.jsonObject(with: CourseIO.encode(miniCourse(gimmicks: [ok], flags: ["f", "show:q2", "paper:q1"]))) as? [String: Any])
        var list = try #require(json["gimmicks"] as? [[String: Any]])
        list.append(["id": "show:q2", "title": "", "trigger": ["kind": "blow", "seconds": 1], "actions": [["kind": "effect", "effect": "dim", "place": "p2"]]])
        list.append(["id": "paper:q1", "title": "", "trigger": ["kind": "sustain", "seconds": 3], "conditions": [["kind": "reading", "question": "q1"]],
                     "actions": [["kind": "setFlag", "flag": "paper:q1", "value": true]]])
        json["gimmicks"] = list
        var turns = try #require(json["turns"] as? [[String: Any]])
        var questions = try #require(turns[0]["questions"] as? [[String: Any]])
        questions[1]["appearsWhen"] = "show:q2"
        turns[0]["questions"] = questions
        json["turns"] = turns
        var c = try CourseIO.decodeCourse(JSONSerialization.data(withJSONObject: json))
        c.refreshReveals()
        #expect(c.gimmick("g") == ok && c.gimmick("show:q2") == nil && c.gimmick("paper:q1") == nil)
        #expect(c.question("q2")?.appearsWhen == nil && c.flags == ["f"])
        // 本当に知らない部品は、今までどおり読めない
        json["gimmicks"] = [["id": "x", "title": "", "trigger": ["kind": "unknown"], "actions": []]]
        #expect(throws: (any Error).self) { try CourseIO.decodeCourse(JSONSerialization.data(withJSONObject: json)) }
    }
}
