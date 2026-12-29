import Foundation
import Testing
@testable import NazoCore

@Suite("部屋の時刻と、時刻で変わる物")
struct RoomTimeTests {
    let hunt = TreasureHunt.room.course(id: "x")

    // MARK: 時刻の範囲

    @Test("時刻の範囲は、終わりの時刻も入り、夜をまたいでもよい")
    func hours() {
        let day = RoomHours(10, 15), night = RoomHours(18, 4)
        #expect((0...23).filter(day.contains) == Array(10...15))
        #expect((0...23).filter(night.contains) == Array(0...4) + Array(18...23))
        #expect(day.label == "午前10時〜午後3時" && RoomHours(0, 0).label == "夜中の0時")
        #expect([25, -1, 24].map(RoomHours.wrap) == [1, 23, 0])
        #expect([5, 12, 18, 23, 2].map { DayPhase.at(hour: $0) } == [.morning, .noon, .evening, .night, .night])
    }

    @Test("時刻だけでは決まらない条件は、分からないとする")
    func triState() {
        let c = Condition.roomTime(RoomHours(9, 12))
        #expect(c.holds(atRoomHour: 9) == true && Condition.not(c).holds(atRoomHour: 9) == false)
        #expect(Condition.has(item: "a").holds(atRoomHour: 9) == nil)
        #expect(Condition.anyOf([.has(item: "a"), c]).holds(atRoomHour: 9) == true)
        #expect(Condition.anyOf([.has(item: "a"), c]).holds(atRoomHour: 1) == nil)
        #expect(Condition.anyOf([c, c]).holds(atRoomHour: 1) == false)
    }

    // MARK: 時刻を変える

    @Test("時計を持っていれば、部屋の時刻を何度でも変えられる。使わないコースでは変わらない")
    func change() {
        var p = Player(hunt)
        #expect(p.engine.roomHour(in: p.state) == 8)
        p.send(.roomTimeSet(hour: 12))
        #expect(p.engine.roomHour(in: p.state) == 8)  // まだ時計を渡していない
        p.send(.start)
        #expect(p.state.has("tool:clock"))
        for h in [12, 3, 26] { p.send(.roomTimeSet(hour: h)) }
        #expect(p.engine.roomHour(in: p.state) == 2 && p.state.wrongUses == nil)

        var other = Player(TreasureHunt.time.course(id: "x"))
        other.send(.start)
        other.send(.roomTimeSet(hour: 12))
        #expect(other.engine.roomHour(in: other.state) == nil && other.state.roomHour == nil)
    }

    @Test("「この時刻の間だけ」は、時計のほかの、どの出し方にも付けられる", arguments: RevealStyle.allCases.filter(\.canLimitHours))
    func limit(_ style: RevealStyle) throws {
        var c = TreasureHunt.small.course(id: "x")
        c.setRoomStart(8)
        let r = Reveal(style, keyFrom: style == .keyChest ? ["q_1"] : [], hours: RoomHours(20, 2))
        c.setReveal(r, for: "q_2")
        c = try CourseIO.decodeCourse(CourseIO.encode(c))
        #expect(c.reveal(of: "q_2") == r)
        #expect(Player(c).engine.mapSpots(in: Player(c).state).first { $0.id == "q_2" }?.hint?.contains("午後8時〜午前2時") == true)
        #expect(Validator.validate(c).isPlayable)
        var p = Player(c)
        p.send(.start)
        if style == .keyChest { p.send(.answer(id: "q_1", text: "たまご")) }
        let event: Event = style == .megaphone ? .speak(texts: Reveal.defaultWords) : style.tool.map { .use(item: $0.itemID, target: "p_2") }
            ?? (style == .keyChest ? .use(item: "key:q_2", target: "p_2") : TreasureTests.act(style, at: "p_2"))
        // 朝は動かない。正しい道具を正しい場所に使ったのなら、まちがいに数えない
        p.send(event)
        #expect(!p.state.flag("show:q_2") && p.state.wrongUses == nil)
        #expect(p.engine.waitsForTime(at: "p_2", in: p.state))
        let t = p.engine.targets(in: p.state)
        #expect(!t.rub.contains("p_2") && !t.look.contains("p_2") && !t.tapGimmicks.contains("p_2") && t.hints.contains("p_2"))
        p.send(.roomTimeSet(hour: 23))
        #expect(!p.engine.waitsForTime(at: "p_2", in: p.state))
        p.send(event)
        #expect(p.state.flag("show:q_2"))
    }

    @Test("合わない道具は、時刻がちがっても、まちがいに数える")
    func wrongTool() {
        var c = TreasureHunt.small.course(id: "x")
        c.setRoomStart(8)
        c.setReveal(Reveal(.mirror, hours: RoomHours(20, 2)), for: "q_2")
        var p = Player(c)
        p.send(.start)
        p.send(.use(item: "tool:blacklight", target: "p_2"))
        #expect(p.state.wrongUses == 1)
        p.send(.use(item: "tool:mirror", target: "p_1"))
        #expect(p.state.wrongUses == 2)
        p.send(.use(item: "tool:mirror", target: "p_2"))
        #expect(p.state.wrongUses == 2)
    }

    @Test("部屋の時刻をやめると、時刻の決まりは外れる。物の表は残る")
    func turnOff() {
        var c = hunt
        c.setRoomStart(nil)
        #expect(c.reveal(of: "q_1")?.hours == nil && c.reveal(of: "q_1")?.hint == RevealStyle.look.defaultHint)
        #expect(c.timeProps.count == 1 && !c.gimmicks.contains { Course.isPropGimmick($0.id) })
        #expect(Player(c).engine.props(in: Player(c).state).isEmpty)
        // 花びんのカギが拾えないので、クリアできないと分かる
        #expect(!Validator.validate(c).isPlayable)
        c.setRoomStart(8)
        #expect(Validator.validate(c).isPlayable)
    }

    @Test("氷なども、部屋の時刻で変わる。始まりは部屋の時刻にそろう")
    func clockReveal() {
        var c = TreasureHunt.small.course(id: "x")
        c.setRoomStart(20)
        c.setReveal(Reveal(.clock, clock: ClockSetting(start: 8, hours: 6, scene: .date)), for: "q_2")
        #expect(c.reveal(of: "q_2")?.clock.start == 20 && c.reveal(of: "q_2")?.guide.contains("午後8時") == true)
        #expect(Validator.validate(c).isPlayable)
        var p = Player(c)
        p.send(.start)
        p.send(.roomTimeSet(hour: 1))
        #expect(!p.state.flag("show:q_2"))
        p.send(.roomTimeSet(hour: 2))
        #expect(p.state.flag("show:q_2"))
    }

    @Test("きっかけ roomTime：範囲に合わせたとき。次のターンでは、合わせておいた時刻でも動く")
    func trigger() {
        var c = TreasureHunt.large.course(id: "x")
        c.setRoomStart(8)
        c.flags.append("夜")
        c.gimmicks.append(Gimmick(id: "g_1", title: "夜になった", trigger: .roomTime(RoomHours(20, 4)), conditions: [.solved(.turn("t_1"))],
                                  actions: [.setFlag(flag: "夜", value: true)]))
        #expect(Validator.validate(c).isPlayable)
        #expect(GimmickTester.run(c.gimmicks.last!, in: c).fired)
        var p = Player(c)
        p.send(.start)
        p.send(.roomTimeSet(hour: 22))
        #expect(!p.state.flag("夜"))
        p.send(.answer(id: "t_1", text: "たから"))
        #expect(p.state.currentTurn == "t_2" && p.state.flag("夜"))
    }

    // MARK: 時刻で変わる物

    @Test("姿は、次の姿の時刻まで続く。夜の姿は朝まで続く")
    func looks() {
        let p = hunt.timeProps[0]
        #expect([0, 4, 5, 9, 10, 17, 18, 23].map { hunt.table(p.looks).index(at: $0) } == [2, 2, 0, 0, 1, 1, 2, 2])
        #expect(p.looks.indices.map { hunt.table(p.looks).hours(of: $0) } == [RoomHours(5, 9), RoomHours(10, 17), RoomHours(18, 4)])
        // 姿が 1 つなら、いつも同じ
        let one = TimeProp(id: "a", name: "石", place: "p", looks: [TimeLook(from: 9, emoji: "🪨")])
        #expect((0...23).allSatisfy { hunt.table(one.looks).hours(of: 0)!.contains($0) } && hunt.table(one.looks).index(at: 3) == 0)
    }

    @Test("物の姿は部屋の時刻で変わり、アイテムはその姿の間だけ、1 回拾える")
    func take() {
        var p = Player(hunt)
        p.send(.start)
        #expect(p.engine.props(in: p.state).map(\.emoji) == ["🌱"])
        p.send(.tap(target: "p_vase"))
        #expect(!p.state.has("key:q_final") && p.engine.targets(in: p.state).hints.contains("p_vase"))
        p.send(.roomTimeSet(hour: 23))
        #expect(p.engine.props(in: p.state).first?.item == "key:q_final")
        #expect(p.engine.targets(in: p.state).tapGimmicks.contains("p_vase"))
        p.send(.tap(target: "p_vase"))
        #expect(p.state.has("key:q_final"))
        #expect(p.engine.props(in: p.state).first?.item == nil && p.engine.props(in: p.state).first?.emoji == "🥀")
    }

    @Test("表を直すと時刻の順に並び、アイテムや物を消すと、仕掛けと場所も片づく")
    func edit() {
        var c = hunt
        var p = c.timeProps[0]
        p.looks[2].from = 1
        c.setProp(p)
        #expect(c.timeProps[0].looks.map(\.from) == [1, 5, 10] && c.timeProps[0].looks[0].item == "key:q_final")
        let before = c
        c.refreshReveals()
        #expect(c == before)
        c.setReveal(nil, for: "q_final")  // カギの宝箱をやめると、カギもなくなる
        #expect(c.timeProps[0].looks.allSatisfy { $0.item == nil } && !c.gimmicks.contains { Course.isPropGimmick($0.id) })
        c.removeProp("vase")
        #expect(c.timeProps.isEmpty && c.place("p_vase") == nil && c.place("p_1") != nil)
    }

    // MARK: 見本と検証

    @Test("「うつりかわる部屋」は、時刻を行き来して最後まで遊べる")
    func playHunt() {
        var p = Player(hunt)
        p.send(.start)
        p.send(.lookAt(target: "p_1", seconds: 2))
        #expect(!p.state.flag("show:q_1"))
        p.send(.roomTimeSet(hour: 12))
        p.send(.lookAt(target: "p_1", seconds: 2))
        p.send(.answer(id: "q_1", text: "にじ"))
        p.send(.roomTimeSet(hour: 0))
        p.send(.rub(target: "p_2", count: 3))
        p.send(.answer(id: "q_2", text: "かえる"))
        p.send(.tap(target: "p_vase"))
        p.send(.answer(id: "q_3", text: "3"))
        p.send(.answer(id: "t_1", text: "じかん"))
        p.send(.use(item: "key:q_final", target: "p_final"))
        p.send(.answer(id: "q_final", text: "2"))
        #expect(p.state.cleared && p.state.wrongUses == nil && p.state.mistakes == 0)
    }

    @Test("部屋の時刻のまちがいを見つける")
    func validate() {
        func messages(_ change: (inout Course) -> Void) -> [String] {
            var c = hunt
            change(&c)
            return Validator.validate(c).errors.map(\.message)
        }
        #expect(messages { $0.gimmicks.append(Gimmick(id: "g", title: "あ", trigger: .roomTime(RoomHours(3, 30)), actions: [.message(text: "a")])) }.contains { $0.contains("30") })
        #expect(messages { $0.roomStart = nil }.contains { $0.contains("オフ") })
        #expect(messages { $0.roomStart = 24 }.contains { $0.contains("はじめの時刻") })
        #expect(messages { $0.props![0].place = "なし" }.contains { $0.contains("置き場所がありません") })
        #expect(messages { $0.props![0].looks = [] }.contains { $0.contains("姿が") })
        // どの時刻でも合わない条件は、詰みになる
        #expect(messages { c in
            let i = c.gimmicks.firstIndex { $0.id == "show:q_final" }!
            c.gimmicks[i].conditions += [.roomTime(RoomHours(0, 1)), .roomTime(RoomHours(2, 3))]
        }.contains { $0.contains("詰み") })
    }

    @Test("部屋の時刻がない前のコースと途中保存も読める")
    func old() throws {
        let c = TreasureHunt.small.course(id: "x")
        let json = String(decoding: try CourseIO.encode(c), as: UTF8.self)
        #expect(!json.contains("roomStart") && !json.contains("props"))
        #expect(try CourseIO.decodeCourse(Data(json.utf8)) == c)
        #expect(try CourseIO.decodeCourse(CourseIO.encode(hunt)) == hunt)
    }

    // MARK: 時代

    let era = TreasureHunt.era.course(id: "x")

    @Test("時代は、くり返さない。名前は「100年前」「いま」のように出す")
    func eras() {
        #expect(era.timeValues.map(era.timeLabel) == ["100年前", "いま", "50年後", "100年後"])
        #expect(era.timeLabel(RoomHours(0, 1)) == "100年前〜いま")
        let t = era.table([TimeLook(from: 1, emoji: "a"), TimeLook(from: 3, emoji: "b")])
        #expect((0...3).map { t.index(at: $0) } == [0, 0, 0, 1])
        #expect([0, 1].map { t.hours(of: $0) } == [RoomHours(0, 2), RoomHours(3, 3)])
        var p = Player(era)
        p.send(.start)
        for (h, want) in [(9, 3), (-1, 0)] {
            p.send(.roomTimeSet(hour: h))
            #expect(p.engine.roomHour(in: p.state) == want)
        }
    }

    @Test("「時をこえる部屋」：昔に書いた字が未来で石になり、さびた箱は時間を戻すと開く")
    func playEra() {
        var p = Player(era)
        func look(_ id: String) -> PropView? { p.engine.props(in: p.state).first { $0.id == id } }
        p.send(.start)
        // いまは壁に書けない。書かないまま未来へ行っても、石はない
        p.send(.tap(target: "p_wall"))
        p.send(.roomTimeSet(hour: 3))
        #expect(look("wall")?.emoji == "🌫️" && look("wall")?.item == nil)
        p.send(.roomTimeSet(hour: 0))
        p.send(.tap(target: "p_wall"))
        #expect(look("wall")?.emoji == "7️⃣" && !p.state.has("i_stone"))
        p.send(.roomTimeSet(hour: 1))
        #expect(look("wall")?.text.contains("きえて") == true)
        p.send(.roomTimeSet(hour: 3))
        p.send(.tap(target: "p_wall"))
        #expect(p.state.has("i_stone") && look("wall")?.item == nil)
        p.send(.use(item: "i_stone", target: "p_2"))
        #expect(p.engine.isAvailable("q_2", in: p.state) && !p.state.has("i_stone"))
        p.send(.lookAt(target: "p_3", seconds: 2))
        // 植物が箱に届くのは 50年後だけ。箱は、時間を戻すまで開かない
        p.send(.tap(target: "p_plant"))
        #expect(!p.state.has("i_box"))
        p.send(.roomTimeSet(hour: 2))
        p.send(.tap(target: "p_plant"))
        #expect(p.state.has("i_box") && !p.state.has("i_key"))
        p.send(.roomTimeSet(hour: 1))
        #expect(!p.state.has("i_box") && p.state.has("i_key"))
        p.send(.use(item: "i_key", target: "p_final"))
        for (q, a) in [("q_1", "みかん"), ("q_2", "さくら"), ("q_3", "いし"), ("t_1", "みらい"), ("q_final", "150")] { p.send(.answer(id: q, text: a)) }
        #expect(p.state.cleared && p.state.wrongUses == nil && p.state.mistakes == 0)
    }

    @Test("持ち物は、その時代に手に入れたときも、すぐ変わる")
    func itemGotInRange() {
        var c = era
        var change = c.itemChanges![0]
        change.hours = RoomHours(2, 3)
        c.setItemChange(change)
        var p = Player(c)
        p.send(.start)
        p.send(.roomTimeSet(hour: 2))
        p.send(.tap(target: "p_plant"))
        #expect(p.state.has("i_key") && !p.state.has("i_box"))
    }

    @Test("時刻と時代を切り替えても、時代を選び直しても、遊べる形のまま")
    func switchKinds() throws {
        var c = hunt
        c.setEras(Course.defaultEras)
        #expect(c.eras == [-100, 0, 100] && c.roomStart == 1 && c.reveal(of: "q_1")?.hours == RoomHours(1, 1))
        #expect(c.timeProps[0].looks.map(\.from) == [0, 1, 2] && Validator.validate(c).isPlayable)
        c.setEras([-100, 50, 100])  // 「いま」は、いつも入る
        #expect(c.eras == [-100, 0, 50, 100] && c.timeProps[0].looks.map(\.from) == [0, 1, 3] && c.roomStart == 1)
        c.setEras([0, 100])
        #expect(c.timeProps[0].looks.map(\.from) == [0, 1] && c.roomStart == 0)
        c.setEras([0])  // 1 つだけにはできない
        #expect(c.eras == [0, 100])
        c.setEras(nil)
        #expect(c.eras == nil && c.roomStart == 8 && c.timeProps[0].looks.map(\.from) == [0, 12])
        #expect(try CourseIO.decodeCourse(CourseIO.encode(era)) == era)
        // 氷などの出し方は、時代では使えないので外れる
        var ice = TreasureHunt.small.course(id: "x")
        ice.setRoomStart(8)
        ice.setReveal(Reveal(.clock), for: "q_2")
        ice.setEras(Course.defaultEras)
        #expect(ice.reveal(of: "q_2") == nil && Validator.validate(ice).isPlayable)
    }

    @Test("変化をやめる・物を消す・オフにすると、その変化で出す謎のことも分かる")
    func removeChange() {
        var c = era
        #expect(c.question(shownBy: "door")?.id == "q_final")
        var off = c
        off.setRoomStart(nil)
        #expect(off.finale.appearsWhen == "prop:door" && Validator.validate(off).errors.contains { $0.message.contains("オフ") })
        off.setRoomStart(1)
        #expect(off.timeProps == c.timeProps && off.itemChanges == c.itemChanges && off.finale == c.finale && Set(off.gimmicks.map(\.id)) == Set(c.gimmicks.map(\.id)))
        #expect(Validator.validate(off).isPlayable)
        var door = c.timeProps.first { $0.id == "door" }!
        door.change = nil
        c.setProp(door)
        #expect(c.finale.appearsWhen == nil && Validator.validate(c).isPlayable)
        c.items.removeAll { $0.id == "i_box" }
        c.refreshReveals()
        #expect(c.itemChanges?.isEmpty == true && c.timeProps.allSatisfy { $0.looks.allSatisfy { $0.item != "i_box" } })
        // 箱がどこにもないコースは、扉が開かないので遊べないと分かる
        var stuck = era
        stuck.removeProp("plant")
        #expect(!Validator.validate(stuck).isPlayable && stuck.place("p_plant") == nil)
    }
}
