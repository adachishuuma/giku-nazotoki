import Foundation
import Testing
@testable import NazoCore

@Suite("時間の仕掛け")
struct TimeTests {
    func at(_ s: Double) -> Sensors { Sensors(elapsed: s) }
    let hunt = TreasureHunt.time.course(id: "x")

    @Test("なくした「くり返す1日」を使った前のコースも読めて、宝箱として遊べる")
    func oldLoop() throws {
        var c = TreasureHunt.small.course(id: "x")
        c.setReveal(Reveal(.chest, guide: "月が のぼる ころだけ、目を さます ものが いる…", hint: "画面の上で 時間が ぐるぐる 回っているよ。「夜」の間に タップしよう"), for: "q_2")
        let i = c.gimmicks.firstIndex { $0.id == "show:q_2" }!
        c.gimmicks[i].conditions = [.inTurn(turn: "t_1")]
        let old = String(decoding: try CourseIO.encode(c), as: UTF8.self)
        let json = old.replacingOccurrences(of: #""kind"\s*:\s*"inTurn","#, with: #""kind":"dayPhase","phase":"night","#, options: .regularExpression)
        #expect(json != old)
        var read = try CourseIO.decodeCourse(Data(json.utf8))
        read.refreshReveals()
        #expect(read.reveal(of: "q_2") == Reveal(.chest) && Validator.validate(read).isPlayable)
        var p = Player(read)
        p.send(.start)
        p.send(.tap(target: "p_2"))
        #expect(p.state.flag("show:q_2"))
    }

    // MARK: 時計

    @Test("時計は、決めた時間だけ進めたときだけ動く。まちがいは数えない")
    func clock() {
        var p = Player(hunt)
        p.send(.start)
        #expect(p.engine.clock(at: "p_3", in: p.state)?.id == "show:q_3")
        // 部屋にあるのは氷と日めくりで、時計は持ち物の道具
        #expect(p.state.has("tool:clock"))
        #expect(p.state.visible.contains { $0.action == .show(place: "p_3", what: .model("ice")) })
        #expect(p.state.visible.contains { $0.action == .show(place: "p_final", what: .model("calendar")) })
        #expect(p.engine.useTargets(of: "tool:clock", in: p.state).contains("p_3"))
        #expect(p.engine.isClockPlace("p_final") && !p.engine.isClockPlace("p_1"))
        // 大謎の時計は、前のターンが終わるまで合わせられない
        #expect(p.engine.clock(at: "p_final", in: p.state) == nil)
        p.send(.clockSet(target: "p_final", hours: 4))
        for h in [0, 3, 5, 16] { p.send(.clockSet(target: "p_3", hours: h)) }
        p.send(.clockSet(target: "p_1", hours: 4))
        #expect(p.state.fired.allSatisfy { !$0.hasPrefix("show:") } && p.state.wrongUses == nil && p.state.mistakes == 0)
        p.send(.clockSet(target: "p_3", hours: 4))
        #expect(p.state.flag("show:q_3") && p.engine.clock(at: "p_3", in: p.state) == nil)
    }

    @Test("時計のことばは、時刻と変わり方に合わせて作る。自分で書いたことばは残す")
    func clockWords() {
        #expect([0, 8, 12, 22, 26].map(ClockSetting.timeLabel) == ["夜中の0時", "午前8時", "昼の12時", "午後10時", "午前2時"])
        let r = Reveal(.clock, clock: ClockSetting(start: 22, hours: 4, scene: .date))
        #expect(r.guide.contains("午後10時") && r.guide.contains("2時間後"))
        #expect(r.with(clock: ClockSetting(start: 22, hours: 2, scene: .date)).guide.contains("ちょうど"))
        #expect(r.with(clock: ClockSetting(start: 9, hours: 3)).guide.contains("3分の1"))
        #expect(r.with(guide: "ひみつ").with(clock: ClockSetting()).guide == "ひみつ")
        #expect(ClockSetting(start: 30, hours: 20, scene: .ice) == ClockSetting(start: 23, hours: 11, scene: .ice))
    }

    @Test("時計は、保存しても読み直せる")
    func roundTrip() throws {
        var c = TreasureHunt.small.course(id: "x")
        let clock = Reveal(.clock, clock: ClockSetting(start: 0, hours: 23, scene: .date))
        c.setReveal(clock, for: "q_1")
        c = try CourseIO.decodeCourse(CourseIO.encode(c))
        #expect(c.reveal(of: "q_1") == clock)
        #expect(c.reveal(of: "q_3")?.style == .rub)
    }

    // MARK: じわじわ手がかり

    @Test("カードをはじめて開いた時から、時間がたつごとに手がかりが増え、星が減る")
    func clues() {
        var p = Player(hunt)
        p.send(.start)
        #expect(!p.engine.hasDueTimer(in: p.state, elapsed: 500))  // 開くまでは増えない
        p.send(.opened(question: "q_1"), at(100))
        p.send(.opened(question: "q_1"), at(120))  // 開き直しても、測り直さない
        #expect(p.engine.nextClue(for: "q_1", in: p.state, elapsed: 110) == 20)
        #expect(!p.engine.hasDueTimer(in: p.state, elapsed: 129))
        p.send(.tick, at(129))
        #expect(p.engine.clues(for: "q_1", in: p.state).isEmpty && p.engine.stars(for: "q_1", in: p.state) == 3)
        #expect(p.engine.hasDueTimer(in: p.state, elapsed: 130))
        p.send(.tick, at(130))
        #expect(p.engine.clues(for: "q_1", in: p.state) == ["答えは 4文字"] && p.engine.stars(for: "q_1", in: p.state) == 2)
        p.send(.tick, at(165))
        #expect(p.engine.clues(for: "q_1", in: p.state).last == "はじめの文字は「に」")
        p.send(.answer(id: "q_1", text: "にわとり"), at(170))
        // 解いたあとは増えない
        #expect(!p.engine.hasDueTimer(in: p.state, elapsed: 999))
        p.send(.tick, at(999))
        #expect(p.state.clues?["q_1"]?.count == 2 && p.engine.stars(for: "q_1", in: p.state) == 1)
        #expect(p.engine.starTotal(in: p.state)! == (1, 3))
        #expect(p.engine.stars(for: "q_2", in: p.state) == nil)
    }

    @Test("おまかせの手がかりは、答えを直しても合う。短い答えを全部は教えない")
    func suggested() {
        #expect(TimedClues.suggested(for: "たまご").texts.count == 3)
        #expect(TimedClues.suggested(for: "かさ").texts == [TimedClues.countToken, TimedClues.firstToken])
        #expect(TimedClues.suggested(for: "え").texts == [TimedClues.countToken])
        #expect(TimedClues.expand(TimedClues.lastToken, answer: "すいか") == "おわりの文字は「か」")
        #expect(TimedClues.expand("自分の文", answer: "すいか") == "自分の文")
    }

    @Test("手がかりは決めた数まで。謎を消すと、いっしょに消える")
    func clueSettings() {
        var c = TreasureHunt.small.course(id: "x")
        c.setTimedClues(TimedClues(["1", "2", "3", "4"], seconds: 15), for: "q_1")
        #expect(c.timedClues(of: "q_1") == TimedClues(["1", "2", "3"], seconds: 15))
        #expect(Validator.validate(c).issues.isEmpty)
        c.removeQuestion("q_1")
        #expect(!c.gimmicks.contains { Course.isClueGimmick($0.id) })
        c.setTimedClues(TimedClues(["1"]), for: "q_2")
        c.setTimedClues(nil, for: "q_2")
        #expect(c.timedClues(of: "q_2") == nil)
    }

    // MARK: 部品 timer

    @Test("timer：遊び始めから・何度でも・ターンの始まりから")
    func timer() {
        var p = Player(miniCourse(gimmicks: [
            Gimmick(id: "once", title: "", trigger: .timer(seconds: 10, from: nil), actions: [.setFlag(flag: "f", value: true)]),
            Gimmick(id: "always", title: "", trigger: .timer(seconds: 10, from: "t1"), actions: [.addCounter(counter: "c", value: 1)], repeat: .always),
        ]))
        for s in 1...35 { p.send(.tick, at(Double(s))) }
        #expect(p.state.flag("f") && p.state.counters["c"] == 3)
        #expect(!p.engine.hasDueTimer(in: p.state, elapsed: 39) && p.engine.hasDueTimer(in: p.state, elapsed: 40))
        // まだ始まっていないターンからは測らない
        var c = TreasureHunt.large.course(id: "x")
        c.gimmicks.append(Gimmick(id: "t2", title: "", trigger: .timer(seconds: 5, from: "t_2"), actions: [.message(text: "!")]))
        var q = Player(c)
        q.send(.tick, at(100))
        #expect(!q.state.fired.contains("t2"))
        for (id, a) in [("t_1", "たから")] { q.send(.answer(id: id, text: a), at(100)) }
        q.send(.tick, at(104))
        #expect(!q.state.fired.contains("t2"))
        q.send(.tick, at(105))
        #expect(q.state.fired.contains("t2"))
    }

    @Test("検証：時間がたつと出る謎は通れる。ない謎から測る・範囲の外はエラー")
    func validate() {
        var c = TreasureHunt.small.course(id: "x")
        c.flags.append("late")
        c.turns[0].questions[1].appearsWhen = "late"
        c.gimmicks.append(Gimmick(id: "g", title: "g", trigger: .timer(seconds: 20, from: "q_1"),
                                  actions: [.setFlag(flag: "late", value: true)]))
        #expect(Validator.validate(c).isPlayable, "\(Validator.validate(c).errors.map(\.message))")
        c.gimmicks[c.gimmicks.count - 1].trigger = .timer(seconds: 20, from: "ない")
        #expect(!Validator.validate(c).isPlayable)
        c.gimmicks[c.gimmicks.count - 1].trigger = .setClock(target: "p_1", start: 8, hours: 30, scene: .ice)
        #expect(!Validator.validate(c).isPlayable)
        // 手がかりは、詰みのチェックのじゃまをしない
        var stuck = hunt
        stuck.gimmicks.removeAll { $0.id == "show:q_final" }
        #expect(Validator.validate(stuck).errors.contains { $0.message.contains("詰み") })
    }

    @Test("作る画面の「試す」で、時間の仕掛けも動く")
    func tester() {
        for id in ["clue:q_1:2", "show:q_2", "show:q_3"] {
            #expect(GimmickTester.run(hunt.gimmick(id)!, in: hunt).fired, "\(id)")
        }
    }

    @Test("時の番人のコースを、最後まで遊べる")
    func playHunt() {
        var p = Player(hunt)
        p.send(.start, at(0))
        p.send(.answer(id: "q_1", text: "にわとり"), at(5))
        p.send(.clockSet(target: "p_2", hours: 3), at(10))
        p.send(.answer(id: "q_2", text: "おばけ"), at(50))
        p.send(.clockSet(target: "p_3", hours: 4), at(60))
        p.send(.answer(id: "q_3", text: "すいか"), at(70))
        p.send(.answer(id: "t_1", text: "とけい"), at(80))
        p.send(.clockSet(target: "p_final", hours: 4), at(90))
        p.send(.answer(id: "q_final", text: "5"), at(95))
        #expect(p.state.cleared)
    }

    @Test("前の版の途中保存も読める")
    func oldSave() throws {
        var o = try JSONSerialization.jsonObject(with: JSONEncoder().encode(GameState.initial(for: hunt))) as! [String: Any]
        o["times"] = nil
        o["clues"] = nil
        let s = try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: o))
        #expect(s.times == nil && Engine(course: hunt).clues(for: "q_1", in: s).isEmpty)
    }
}
