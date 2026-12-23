import Testing
@testable import NazoCore

@Suite("M5 検証")
struct ValidatorTests {
    func sample() throws -> Course { try CourseIO.loadSampleCourse() }

    func messages(_ c: Course, _ sev: ValidationIssue.Severity = .error) -> [String] {
        Validator.validate(c).issues.filter { $0.severity == sev }.map(\.message)
    }

    @Test("見本コースはエラーなしで遊べる（クリアまで届く）")
    func sampleIsPlayable() throws {
        let r = Validator.validate(try sample())
        #expect(r.errors.isEmpty, "\(r.errors.map(\.message))")
        #expect(r.isPlayable)
    }

    @Test("ID：ない置き場所・重なった ID")
    func ids() throws {
        var c = try sample()
        c.turns[0].questions[0].place = "p_nowhere"
        c.items.append(c.items[0])
        let m = messages(c)
        #expect(m.contains { $0.contains("p_nowhere") })
        #expect(m.contains { $0.contains("i_star") && $0.contains("重なって") })
    }

    @Test("ID：仕掛けの部品が使う旗・アイテムがない")
    func partRefs() throws {
        var c = try sample()
        c.gimmicks[0].conditions = [.flag(flag: "f_x", value: true), .has(item: "i_x")]
        let m = messages(c)
        #expect(m.contains { $0.contains("旗「f_x」") })
        #expect(m.contains { $0.contains("アイテム「i_x」") })
    }

    @Test("値の範囲：回数・秒・距離・角度")
    func ranges() throws {
        var c = try sample()
        c.gimmicks[0].memory = .count(n: 51)
        c.gimmicks[1].trigger = .lookAt(target: "p_ceiling", seconds: 0.1)
        c.gimmicks[2].conditions = [.near(target: "p_desk", distance: 20)]
        c.places[4].view?.maxAngleDeg = 200
        let m = messages(c)
        #expect(m.contains { $0.contains("回数 51回") })
        #expect(m.contains { $0.contains("秒 0.1秒") })
        #expect(m.contains { $0.contains("距離 20m") })
        #expect(m.contains { $0.contains("角度 200°") })
    }

    @Test("つなぎ方：答えと違う・長さを超える・漢字")
    func joins() throws {
        var c = try sample()
        c.turns[0].answers = ["うえみる"]
        #expect(messages(c).contains { $0.contains("「うえみろ」が、正式な答え「うえみる」と違います") })

        c = try sample()
        c.turns[0].join.picks[0].index = 9
        #expect(messages(c).contains { $0.contains("9 文字目は取り出せません") })

        c = try sample()
        c.turns[0].questions[0].answers = ["希望", "きぼう"]
        #expect(messages(c).contains { $0.contains("ひらがなにしてください") })
    }

    @Test("仕掛けの小問に答えを出す仕掛けがない")
    func gimmickQuestion() throws {
        var c = try sample()
        c.turns[1].questions[0].gimmick = nil
        c.gimmicks[1].actions = [.magnify(text: "x", place: "p_ceiling")]
        #expect(messages(c).contains { $0.contains("答えを出す仕掛けがありません") })
    }

    @Test("ループ：何度でも動く仕掛けが輪になる")
    func loop() {
        let c = miniCourse(gimmicks: [
            Gimmick(id: "g1", title: "A", trigger: .flagSet(flag: "f"), actions: [.setFlag(flag: "g", value: true)], repeat: .always),
            Gimmick(id: "g2", title: "B", trigger: .flagSet(flag: "g"), actions: [.setFlag(flag: "f", value: true)], repeat: .always),
        ])
        #expect(messages(c).contains { $0.contains("輪になっています") })
    }

    @Test("詰み：鍵が手に入らないとクリアに届かない")
    func stuck() throws {
        var c = try sample()
        // かけらを合わせても鍵にならない
        c.gimmicks[2].actions = [.message(text: "何も起きない")]
        let m = messages(c)
        #expect(m.contains { $0.contains("詰み") && $0.contains("星月太陽の鍵") }, "\(m)")
    }

    @Test("詰み：仕掛けの小問が解けないとターンの答えも出せない")
    func stuckGimmickQuestion() throws {
        var c = try sample()
        // 天井を見る条件を満たせない（見ていない、を同時に求める）
        c.gimmicks[1].conditions = [.lookingAt(target: "p_ceiling"), .not(.lookingAt(target: "p_ceiling"))]
        // それでも q_e はターン2の答えに使っていないのでクリアできる
        #expect(Validator.validate(c).isPlayable)
    }

    @Test("注意：ヒントがない・使われない置き場所")
    func warnings() throws {
        var c = try sample()
        c.turns[0].questions[0].hints = []
        c.places.append(Place(id: "p_extra", label: "使わない所", mode: .hand))
        let w = messages(c, .warning)
        #expect(w.contains { $0.contains("ヒントがありません") })
        #expect(w.contains { $0.contains("使わない所") })
        #expect(Validator.validate(c).isPlayable)
    }

    @Test("注意：取られたあとに使うアイテム")
    func takenThenUsed() throws {
        var c = try sample()
        c.gimmicks[3].conditions.append(.has(item: "i_star"))
        #expect(messages(c, .warning).contains { $0.contains("取られたあと使えない") })
    }
}
