import Testing
@testable import NazoCore

private func g(_ trigger: Trigger, _ conditions: [Condition] = [], memory: Memory? = nil,
               _ actions: [Action] = [.message(text: "ok")], repeat r: Repeat = .always) -> Gimmick {
    Gimmick(id: "g", title: "試し", trigger: trigger, conditions: conditions, memory: memory, actions: actions, repeat: r)
}

private let ok: [Action] = [.message(text: "ok")]

@Suite("M2 部品：きっかけ")
struct TriggerTests {
    /// (仕掛けのきっかけ, 合うできごと, 合わないできごと)
    static let cases: [(Trigger, Event, Event)] = [
        (.start, .start, .shake),
        (.tap(target: "p1"), .tap(target: "p1"), .tap(target: "p2")),
        (.lookAt(target: "p1", seconds: 2), .lookAt(target: "p1", seconds: 2.5), .lookAt(target: "p1", seconds: 1)),
        (.approach(target: "p1", distance: 0.5), .approach(target: "p1", distance: 0.4), .approach(target: "p1", distance: 0.9)),
        (.peek(target: "p1"), .peek(target: "p1"), .peek(target: "p2")),
        (.rub(target: "p1", count: 2), .rub(target: "p1", count: 2), .rub(target: "p1", count: 1)),
        (.pinch(target: "p1"), .pinch(target: "p1"), .pinch(target: "p2")),
        (.trace(target: "p1", shape: "star"), .trace(target: "p1", shape: "star"), .trace(target: "p1", shape: "circle")),
        (.shake, .shake, .start),
        (.tilt(direction: .faceDown), .tilt(direction: .faceDown), .tilt(direction: .left)),
        (.speak(words: ["ひらけごま"]), .speak(texts: ["開けゴマ"]), .speak(texts: ["こんにちは"])),
    ]

    @Test("合うときは動き、合わないときは動かない", arguments: 0..<cases.count)
    func matchAndMiss(i: Int) {
        let (t, hit, miss) = Self.cases[i]
        var p = Player(miniCourse(gimmicks: [g(t)]))
        p.send(miss)
        #expect(p.lastActions.isEmpty, "\(t.kind) が合わないできごとで動いた")
        p.send(hit)
        #expect(p.lastActions == ok, "\(t.kind) が動かなかった")
    }

    @Test("combine：順番を問わない／問う")
    func combine() {
        var p = Player(miniCourse(gimmicks: [
            g(.combine(items: ["a", "b"], ordered: false), [], [.give(item: "c")], repeat: .once),
            Gimmick(id: "start", title: "", trigger: .start, actions: [.give(item: "a"), .give(item: "b")]),
        ]))
        p.send(.combine(items: ["a"]))
        #expect(p.lastActions.isEmpty)
        // 持っていないと合わせられない
        p.send(.combine(items: ["b", "a"]))
        #expect(p.lastActions.isEmpty)
        p.send(.start)
        p.send(.combine(items: ["b", "a"]))
        #expect(p.lastActions == [.give(item: "c")])

        var q = Player(miniCourse(gimmicks: [
            g(.combine(items: ["a", "b"], ordered: true)),
            Gimmick(id: "start", title: "", trigger: .start, actions: [.give(item: "a"), .give(item: "b")]),
        ]))
        q.send(.start)
        q.send(.combine(items: ["b", "a"]))
        #expect(q.lastActions.isEmpty)
        q.send(.combine(items: ["a", "b"]))
        #expect(q.lastActions == ok)
    }

    @Test("use：持っているアイテムを決めた置き場所に使ったとき")
    func use() {
        var p = Player(miniCourse(gimmicks: [
            g(.use(item: "a", target: "p1")),
            Gimmick(id: "start", title: "", trigger: .start, actions: [.give(item: "a")]),
        ]))
        p.send(.use(item: "a", target: "p1"))
        #expect(p.lastActions.isEmpty)
        p.send(.start)
        p.send(.use(item: "a", target: "p2"))
        #expect(p.lastActions.isEmpty)
        p.send(.use(item: "a", target: "p1"))
        #expect(p.lastActions == ok)
    }

    @Test("answer：correct で正解・まちがいを分けられる")
    func answer() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "wrong", title: "", trigger: .answer(question: "q1", correct: false), actions: [.message(text: "ちがう")], repeat: .always),
            Gimmick(id: "any", title: "", trigger: .answer(question: "q1", correct: nil), actions: [.message(text: "入力")], repeat: .always),
        ]))
        p.send(.answer(id: "q1", text: "x"))
        #expect(p.lastActions == [.message(text: "ちがう"), .message(text: "入力")])
        p.send(.answer(id: "q1", text: "アイウ"))
        #expect(p.lastActions == [.message(text: "入力")])
    }

    @Test("solved：小問・ターンが解けたとき")
    func solved() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "q", title: "", trigger: .solved(.question("q1")), actions: [.message(text: "q1")]),
            Gimmick(id: "t", title: "", trigger: .solved(.turn("t1")), actions: [.message(text: "t1")]),
        ]))
        p.send(.answer(id: "q1", text: "あいう"))
        #expect(p.lastActions == [.message(text: "q1")])
        p.send(.answer(id: "t1", text: "あ"))
        #expect(p.lastActions == [.nextTurn, .message(text: "t1")])
    }

    @Test("itemGot：初めて手に入れたときだけ")
    func itemGot() {
        var p = Player(miniCourse(gimmicks: [
            g(.itemGot(item: "a"), [], [.message(text: "got")]),
            Gimmick(id: "give", title: "", trigger: .tap(target: "p1"), actions: [.give(item: "a")], repeat: .always),
        ]))
        p.send(.tap(target: "p1"))
        #expect(p.lastActions == [.give(item: "a"), .message(text: "got")])
        p.send(.tap(target: "p1"))
        #expect(p.lastActions == [.give(item: "a")])
    }

    @Test("flagSet：旗が立ったとき（立っていない→立った）")
    func flagSet() {
        var p = Player(miniCourse(gimmicks: [
            g(.flagSet(flag: "f"), [], [.message(text: "flag")]),
            Gimmick(id: "set", title: "", trigger: .tap(target: "p1"), actions: [.setFlag(flag: "f", value: true)], repeat: .always),
        ]))
        p.send(.tap(target: "p1"))
        #expect(p.lastActions.last == .message(text: "flag"))
        p.send(.tap(target: "p1"))
        #expect(p.lastActions == [.setFlag(flag: "f", value: true)])
    }
}

@Suite("M2 部品：条件")
struct ConditionTests {
    static let give: Gimmick = Gimmick(id: "give", title: "", trigger: .start, actions: [.give(item: "a"), .setFlag(flag: "f", value: true), .addCounter(counter: "c", value: 3)])

    /// (条件, 満たすセンサー, 満たさないセンサー, start を先に送るか)
    static let cases: [(Condition, Sensors, Sensors, Bool)] = [
        (.lookingAt(target: "p1"), Sensors(lookingAt: "p1"), Sensors(lookingAt: "p2"), false),
        (.near(target: "p1", distance: 1), Sensors(distances: ["p1": 0.5]), Sensors(distances: ["p1": 2]), false),
        (.phoneHeight(min: nil, max: 0.9), Sensors(phoneHeight: 0.6), Sensors(phoneHeight: 1.4), false),
        (.elapsed(op: .ge, seconds: 60), Sensors(elapsed: 61), Sensors(elapsed: 10), false),
        (.anyOf([.near(target: "p1", distance: 1), .lookingAt(target: "p1")]), Sensors(lookingAt: "p1"), Sensors(lookingAt: "p2"), false),
        (.not(.lookingAt(target: "p1")), Sensors(lookingAt: "p2"), Sensors(lookingAt: "p1"), false),
    ]

    @Test("センサーの値で決まる条件", arguments: 0..<cases.count)
    func sensorConditions(i: Int) {
        let (c, yes, no, _) = Self.cases[i]
        var p = Player(miniCourse(gimmicks: [g(.tap(target: "p1"), [c])]))
        p.send(.tap(target: "p1"), no)
        #expect(p.lastActions.isEmpty, "\(c.kind) を満たさないのに動いた")
        p.send(.tap(target: "p1"), yes)
        #expect(p.lastActions == ok, "\(c.kind) を満たすのに動かなかった")
    }

    /// (条件, 最初は満たさない＝true／最初から満たす＝false)
    static let stateCases: [(Condition, Bool)] = [
        (.has(item: "a"), true),
        (.notHas(item: "a"), false),
        (.flag(flag: "f", value: true), true),
        (.flag(flag: "f", value: false), false),
        (.counter(counter: "c", op: .ge, value: 3), true),
        (.counter(counter: "c", op: .lt, value: 3), false),
    ]

    @Test("遊びの状態で決まる条件", arguments: 0..<stateCases.count)
    func stateConditions(i: Int) {
        let (c, startsFalse) = Self.stateCases[i]
        var p = Player(miniCourse(gimmicks: [g(.tap(target: "p1"), [c]), Self.give]))
        p.send(.tap(target: "p1"))
        #expect(p.lastActions.isEmpty == startsFalse)
        p.send(.start)
        p.send(.tap(target: "p1"))
        #expect(p.lastActions.isEmpty == !startsFalse)
    }

    @Test("solved・inTurn")
    func solvedAndInTurn() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "s", title: "", trigger: .tap(target: "p1"), conditions: [.solved(.question("q1"))], actions: [.message(text: "s")], repeat: .always),
            Gimmick(id: "t", title: "", trigger: .tap(target: "p1"), conditions: [.inTurn(turn: "t1")], actions: [.message(text: "t")], repeat: .always),
        ]))
        p.send(.tap(target: "p1"))
        #expect(p.lastActions == [.message(text: "t")])
        p.send(.answer(id: "q1", text: "あいう"))
        p.send(.answer(id: "t1", text: "あ"))
        p.send(.tap(target: "p1"))
        #expect(p.lastActions == [.message(text: "s")])
    }

}

@Suite("M2 部品：記憶")
struct MemoryTests {
    @Test("count：n 回で満たし、途中経過を返す（reveal は少しずつ）")
    func count() {
        var p = Player(miniCourse(gimmicks: [
            g(.rub(target: "p1", count: 1), [.lookingAt(target: "p1")], memory: .count(n: 3),
              [.reveal(text: "12", place: "p1"), .message(text: "番号が出た")], repeat: .once),
        ]))
        let dark = Sensors(lookingAt: "p1")
        p.send(.rub(target: "p1", count: 1), Sensors(lookingAt: "p2"))
        #expect(p.lastOutputs.isEmpty)
        p.send(.rub(target: "p1", count: 1), dark)
        #expect(p.lastOutputs.contains(.progress(gimmick: "g", current: 1, total: 3)))
        #expect(p.lastOutputs.contains(.action(.reveal(text: "12", place: "p1"), gimmick: "g", progress: 1.0 / 3)))
        #expect(!p.lastActions.contains(.message(text: "番号が出た")))
        p.send(.rub(target: "p1", count: 2), dark)
        p.send(.rub(target: "p1", count: 3), dark)
        #expect(p.lastActions == [.reveal(text: "12", place: "p1"), .message(text: "番号が出た")])
        #expect(p.state.visible == [VisibleEntry(action: .reveal(text: "12", place: "p1"), progress: 1)])
        p.send(.rub(target: "p1", count: 4), dark)
        #expect(p.lastActions.isEmpty)
    }

    @Test("sequence：決めた順番どおり。まちがえたら最初から")
    func sequence() {
        var p = Player(miniCourse(gimmicks: [
            g(.tap(target: "p1"), memory: .sequence(steps: [.tap(target: "p1"), .tap(target: "p2"), .tap(target: "p3")], resetOnMiss: true)),
        ]))
        p.send(.tap(target: "p1"))
        p.send(.tap(target: "p3"))  // まちがい → 最初から
        p.send(.tap(target: "p2"))
        p.send(.tap(target: "p3"))
        #expect(p.lastActions.isEmpty)
        p.send(.tap(target: "p1"))
        p.send(.tap(target: "p2"))
        p.send(.tap(target: "p3"))
        #expect(p.lastActions == ok)
    }

    @Test("collect：対象を全部（順不同）")
    func collect() {
        var p = Player(miniCourse(gimmicks: [
            g(.peek(target: "p1"), memory: .collect(targets: ["p1", "p2"])),
        ]))
        p.send(.peek(target: "p2"))
        p.send(.peek(target: "p2"))
        #expect(p.lastActions.isEmpty)
        p.send(.peek(target: "p3"))
        #expect(p.lastOutputs.isEmpty)
        p.send(.peek(target: "p1"))
        #expect(p.lastActions == ok)
    }

    @Test("slots：決めた場所に決めたアイテムを全部")
    func slots() {
        var p = Player(miniCourse(gimmicks: [
            g(.use(item: "a", target: "p1"), memory: .slots(["p1": "a", "p2": "b"])),
            Gimmick(id: "start", title: "", trigger: .start, actions: [.give(item: "a"), .give(item: "b")]),
        ]))
        p.send(.start)
        p.send(.use(item: "b", target: "p1"))
        p.send(.use(item: "b", target: "p2"))
        #expect(p.lastActions.isEmpty)
        #expect(p.lastOutputs.contains(.progress(gimmick: "g", current: 1, total: 2)))
        p.send(.use(item: "a", target: "p1"))
        #expect(p.lastActions == ok)
    }

    @Test("pattern：入力の並びが一致")
    func pattern() {
        var p = Player(miniCourse(gimmicks: [
            g(.tap(target: "p1"), memory: .pattern(["p2", "p1", "p2"])),
        ]))
        p.send(.tap(target: "p1"))
        p.send(.tap(target: "p2"))
        p.send(.tap(target: "p1"))
        #expect(p.lastActions.isEmpty)
        p.send(.tap(target: "p2"))
        #expect(p.lastActions == ok)
    }

    @Test("hold：条件を満たしたまま一定時間")
    func hold() {
        var p = Player(miniCourse(gimmicks: [
            g(.lookAt(target: "p1", seconds: 0), [.near(target: "p1", distance: 1)], memory: .hold(seconds: 3)),
        ]))
        p.send(.lookAt(target: "p1", seconds: 0.5), Sensors(distances: ["p1": 0.5], elapsed: 10))
        p.send(.lookAt(target: "p1", seconds: 1), Sensors(distances: ["p1": 2], elapsed: 11))  // 条件が切れる
        p.send(.lookAt(target: "p1", seconds: 1.5), Sensors(distances: ["p1": 0.5], elapsed: 12))
        p.send(.lookAt(target: "p1", seconds: 2), Sensors(distances: ["p1": 0.5], elapsed: 14))
        #expect(p.lastActions.isEmpty)
        p.send(.lookAt(target: "p1", seconds: 2.5), Sensors(distances: ["p1": 0.5], elapsed: 15))
        #expect(p.lastActions == ok)
    }
}

@Suite("M2 部品：結果")
struct ActionTests {
    @Test("show・hide・showText・magnify は visible に残り、hide で消える")
    func visible() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "show", title: "", trigger: .tap(target: "p1"), actions: [
                .show(place: "p1", what: .model("chest")), .showText(text: "x", place: "p1", style: .plain),
                .magnify(text: "y", place: "p2"), .drawLines(places: ["p1", "p2"], close: true),
            ], repeat: .always),
            Gimmick(id: "hide", title: "", trigger: .tap(target: "p2"), actions: [.hide(place: "p1", what: nil)], repeat: .always),
        ]))
        p.send(.tap(target: "p1"))
        p.send(.tap(target: "p1"))
        #expect(p.state.visible.count == 4)
        p.send(.tap(target: "p2"))
        #expect(p.state.visible.map(\.action) == [.magnify(text: "y", place: "p2"), .drawLines(places: ["p1", "p2"], close: true)])
    }

    @Test("give・take・setFlag・addCounter・solve・openQuestion・nextTurn・clear が状態を変える")
    func stateChanges() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "g", title: "", trigger: .tap(target: "p1"), actions: [
                .give(item: "a"), .give(item: "b"), .take(item: "a"), .setFlag(flag: "g", value: true),
                .addCounter(counter: "c", value: 2), .addCounter(counter: "c", value: 3), .solve(question: "q1"),
                .openQuestion(question: "qf"), .effect(effect: .sparkle, place: "p1"), .sound(name: "ding"),
                .haptic(style: .success), .message(text: "m"), .nextTurn,
            ]),
            Gimmick(id: "end", title: "", trigger: .tap(target: "p3"), actions: [.clear]),
        ]))
        p.send(.tap(target: "p1"))
        #expect(p.state.inventory == ["b"])
        #expect(p.state.flag("g"))
        #expect(p.state.counters["c"] == 5)
        #expect(p.state.isSolved("q1"))
        #expect(p.state.opened == ["qf"])
        #expect(p.state.currentTurn == nil)
        #expect(p.engine.isAvailable("qf", in: p.state))
        #expect(!p.state.cleared)
        p.send(.tap(target: "p3"))
        #expect(p.state.cleared)
    }
}
