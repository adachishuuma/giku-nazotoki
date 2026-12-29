import Foundation
import Testing
@testable import NazoCore

@Suite("宝さがし：出し方のひな形・場所のことば・地図・宝石")
struct TreasureTests {
    static func act(_ style: RevealStyle, at p: String) -> Event {
        switch style {
        case .look: .lookAt(target: p, seconds: 2)
        case .rub: .rub(target: p, count: 3)
        case .approach: .approach(target: p, distance: 0.4)
        case .chest, .keyChest: .tap(target: p)
        default: .use(item: style.tool!.itemID, target: p)
        }
    }

    @Test("ことばが出て、動かすと謎が出て、ことばは消える", arguments: RevealStyle.allCases.filter { $0 != .keyChest && $0.tool == nil })
    func reveal(style: RevealStyle) {
        var c = miniCourse(gimmicks: [], flags: [])
        c.turns[0].questions.removeLast()
        let ok = c.setReveal(Reveal(style, guide: "やってみて"), for: "q1")
        #expect(ok)
        #expect(c.reveal(of: "q1") == Reveal(style, guide: "やってみて"))
        var p = Player(c)
        p.send(.start)
        #expect(p.engine.guides(in: p.state) == [GimmickGuide(gimmick: "show:q1", place: "p1", text: "やってみて")])
        #expect(!p.engine.isAvailable("q1", in: p.state))
        #expect(p.state.visible.isEmpty == (style.model == nil))
        p.send(Self.act(style, at: "p1"))
        #expect(p.engine.isAvailable("q1", in: p.state))
        #expect(p.engine.guides(in: p.state).isEmpty)
        // やめると元に戻る
        c.setReveal(nil, for: "q1")
        #expect(c.gimmicks.allSatisfy { $0.id.hasPrefix("tool:") } && c.flags.isEmpty && c.question("q1")?.appearsWhen == nil)
    }

    @Test("置き場所のない謎には付けられない")
    func needsPlace() {
        var c = miniCourse(gimmicks: [])
        let ok = c.setReveal(Reveal(.look), for: "qf")
        #expect(!ok)
        #expect(c.gimmicks.isEmpty)
    }

    @Test("カギ 1 つなら解いたらすぐカギ、消した謎はカギから外れ、エラーで分かる")
    func singleKey() {
        var c = TreasureHunt.small.course(id: "x")
        c.setReveal(Reveal(.keyChest, keyFrom: ["q_1"]), for: "q_final")
        #expect(Validator.validate(c).isPlayable)
        var p = Player(c)
        p.send(.start)
        p.send(.answer(id: "q_1", text: "たまご"))
        #expect(p.held == ["key:q_final"])
        c.removeQuestion("q_1")
        #expect(c.reveal(of: "q_final")?.keyFrom == [])
        #expect(!Validator.validate(c).isPlayable)
    }

    @Test("カギを部屋に隠すと、はじめから置いてあり、タップで拾える")
    func roomKey() {
        var c = TreasureHunt.small.course(id: "x")
        c.setReveal(Reveal(.keyChest, keyPlace: "p_key"), for: "q_final")
        #expect(c.reveal(of: "q_final")?.keyPlace == "p_key")
        #expect(c.reveal(of: "q_final")?.keyFrom == [])
        #expect(Validator.validate(c).isPlayable, "\(Validator.validate(c).errors.map(\.message))")
        var p = Player(c)
        p.send(.start)
        #expect(p.state.visible.contains { $0.action == .show(place: "p_key", what: .item("key:q_final")) })
        #expect(p.engine.targets(in: p.state).tapGimmicks.contains("p_key"))
        p.send(.tap(target: "p_key"))
        #expect(p.held == ["key:q_final"])
        #expect(!p.state.visible.contains { $0.action == .show(place: "p_key", what: .item("key:q_final")) })
        // 置き場所を消すと、部屋のカギも外れる
        c.places.removeAll { $0.id == "p_key" }
        c.refreshReveals()
        #expect(c.reveal(of: "q_final")?.keyPlace == nil)
    }

    @Test("謎のカギと部屋のカギを合わせると、かけらになる")
    func roomKeyPieces() {
        var c = TreasureHunt.small.course(id: "x")
        #expect(c.reveal(of: "q_final") == Reveal(.keyChest, keyFrom: ["q_1"], keyPlace: "p_key"))  // ひな形もこの形
        c.setReveal(Reveal(.keyChest, keyFrom: ["q_1"], keyPlace: "p_key"), for: "q_final")
        #expect(c.reveal(of: "q_final") == Reveal(.keyChest, keyFrom: ["q_1"], keyPlace: "p_key"))
        var p = Player(c)
        p.send(.start)
        p.send(.answer(id: "q_1", text: "たまご"))
        p.send(.tap(target: "p_key"))
        #expect(Set(p.held) == ["piece:q_final:1", "piece:q_final:2"])
        p.send(.combine(items: ["piece:q_final:1", "piece:q_final:2"]))
        #expect(p.held == ["key:q_final"])
    }

    @Test("あとの謎・自分はカギに選べない")
    func keyOrder() {
        var c = TreasureHunt.large.course(id: "x")
        #expect(c.keySources(for: "q_2").map(\.id) == ["q_1"])
        c.setReveal(Reveal(.keyChest, keyFrom: ["q_2", "q_5", "q_1"]), for: "q_2")
        #expect(c.reveal(of: "q_2")?.keyFrom == ["q_1"])
    }

    @Test("作り直しても同じ。ターンを消しても壊れた参照が残らない")
    func refresh() throws {
        for size in TreasureHunt.allCases {
            var c = size.course(id: "x")
            let before = c
            c.refreshReveals()
            #expect(c == before)
            #expect(try CourseIO.decodeCourse(CourseIO.encode(c)) == c)
        }
        var c = TreasureHunt.large.course(id: "x")
        c.removeTurn("t_1")
        c.setReveal(Reveal(.keyChest, keyFrom: ["q_4"]), for: "q_final")
        let r = Validator.validate(c)
        #expect(r.errors.isEmpty, "\(r.errors.map(\.message))")
    }

    @Test("宝さがしのもとは、そのまま遊べて注意も出ない", arguments: TreasureHunt.allCases)
    func huntIsPlayable(size: TreasureHunt) {
        let r = Validator.validate(size.course(id: "x"))
        #expect(r.issues.isEmpty, "\(r.issues.map(\.message))")
    }

    @Test("宝さがしを通しで遊ぶ。地図の霧が晴れ、宝石が豪華になる")
    func playHunt() {
        var p = Player(TreasureHunt.large.course(id: "x"))
        func status(_ id: String) -> MapSpot.Status? { p.engine.mapSpots(in: p.state).first { $0.id == id }?.status }
        p.send(.start)
        #expect(p.engine.mapSpots(in: p.state).map(\.id) == ["q_1", "q_2", "q_3", "t_1", "q_4", "q_5", "q_6", "t_2", "q_final"])
        #expect(status("q_1") == .open && status("q_2") == .gimmick && status("q_4") == .fog && status("q_final") == .fog)
        #expect(p.engine.mapSpots(in: p.state)[1].placeLabel == "時計の下")
        #expect(p.engine.mapSpots(in: p.state)[0].placeLabel == nil)  // 探す謎の場所は教えない
        // 2 ターン目の宝箱は、まだ開かない
        p.send(.tap(target: "p_6"))
        #expect(!p.state.flag("show:q_6"))

        p.send(.answer(id: "q_1", text: "たまご"))
        p.send(.lookAt(target: "p_2", seconds: 2), Sensors(lookingAt: "p_2"))
        p.send(.answer(id: "q_2", text: "かさ"))
        // 小問C を残したまま合言葉を当てても、あとから戻れる（詰まない）
        p.send(.answer(id: "t_1", text: "たから"))
        #expect(p.state.currentTurn == "t_2" && status("q_3") == .gimmick && status("q_4") == .open)
        p.send(.rub(target: "p_3", count: 3))
        p.send(.answer(id: "q_3", text: "そら"))
        p.send(.answer(id: "q_4", text: "ほし"))
        p.send(.approach(target: "p_5", distance: 0.5))
        p.send(.answer(id: "q_5", text: "うみ"))
        p.send(.tap(target: "p_6"))
        p.send(.answer(id: "q_6", text: "せんぷうき"))
        #expect(status("q_final") == .fog)
        p.send(.answer(id: "t_2", text: "ほうせき"))
        #expect(status("q_final") == .gimmick)
        // 部屋に隠したカギのかけらを拾う
        p.send(.tap(target: "p_key"))
        p.send(.combine(items: p.held))
        #expect(p.held == ["key:q_final"])
        p.send(.use(item: "key:q_final", target: "p_final"))
        #expect(p.held.isEmpty && status("q_final") == .open)
        p.send(.answer(id: "q_final", text: "7"))
        #expect(p.state.cleared)

        let gems = p.engine.gems(in: p.state).map(\.gem)
        #expect(gems == gems.sorted() && gems.first == .crystal && gems.last == .diamond && gems.count == 7)
    }

    @Test("宝石は、数が少なくても最後がダイヤモンド。大謎より前では出ない")
    func gemScale() {
        for total in 1...20 {
            let row = (1...total).map { Gem.reward(solved: $0, of: total) }
            #expect(row == row.sorted() && row.last == .diamond)
        }
    }

    @Test("見本：宝箱が最初から見え、天井のことばはターン2から。何度でも動く仕掛けのことばも消える")
    func sampleGuides() throws {
        var p = Player(try CourseIO.loadSampleCourse())
        p.send(.start)
        #expect(p.state.visible.map(\.action) == [.show(place: "p_chest", what: .model("chest"))])
        #expect(p.engine.guides(in: p.state).map(\.gimmick) == ["g_look_wall", "g_open_chest"])
        p.send(.lookAt(target: "p_wall", seconds: 2))
        #expect(p.engine.guides(in: p.state).map(\.gimmick) == ["g_open_chest"])
        p.send(.answer(id: "t1", text: "うえみろ"))
        #expect(p.engine.guides(in: p.state).map(\.gimmick) == ["g_ceiling", "g_open_chest"])
        let spots = p.engine.mapSpots(in: p.state)
        #expect(spots.last?.status == .fog)
    }

    @Test("やり方まで言う前のことばは新しいことばに、作る人が書いたことばとヒントはそのまま")
    func oldGuides() throws {
        var c = TreasureHunt.small.course(id: "x")
        let i = try #require(c.gimmicks.firstIndex { $0.id == "show:q_3" })
        c.gimmicks[i].guide = "ここを 指で こすってみよう"
        c.gimmicks[i].hint = nil
        c.refreshReveals()
        #expect(c == TreasureHunt.small.course(id: "x"))
        c.setReveal(Reveal(.rub, guide: "銀のさびた皿", hint: "みがこう"), for: "q_3")
        c.refreshReveals()
        #expect(c.reveal(of: "q_3") == Reveal(.rub, guide: "銀のさびた皿", hint: "みがこう"))
    }

    @Test("地図のことばは、やり方を言わない")
    func guidesDoNotSpoil() {
        for s in RevealStyle.allCases {
            for word in ["タップ", "こす", "見つめ", "近づ", "スイッチ"] { #expect(!s.defaultGuide.contains(word), "\(s)") }
        }
    }

    @Test("ことばのない古い JSON も読める")
    func oldJSON() throws {
        let g = try JSONDecoder().decode(Gimmick.self, from: Data(#"{"id":"g","title":"t","trigger":{"kind":"shake"},"actions":[]}"#.utf8))
        #expect(g.guide == nil)
    }
}
