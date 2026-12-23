import Testing
@testable import NazoCore

@Suite("M2 見本コースを通しで遊ぶ")
struct SampleCourseTests {
    @Test("できごとを手で流してクリアまで進む")
    func playThrough() throws {
        var p = Player(try CourseIO.loadSampleCourse())
        p.send(.start)
        #expect(p.state.currentTurn == "t1")
        #expect(p.engine.availableQuestions(in: p.state).map(\.id) == ["q_a", "q_b", "q_c", "q_d"])

        // 1. 小問A・B・C を答える（書き方の揺れも正解）
        p.send(.answer(id: "q_a", text: "キボウ"))
        #expect(p.lastOutputs.contains(.answerJudged(id: "q_a", correct: true)))
        p.send(.answer(id: "q_b", text: "鉛筆"))
        p.send(.answer(id: "q_c", text: "かがみ"))
        // まちがいはミスに数える
        p.send(.answer(id: "q_d", text: "あお"))
        #expect(p.state.mistakes == 1)

        // 2. 壁を 2 秒見つめる → 壁に「きいろ」 → 小問D に答える
        p.send(.lookAt(target: "p_wall", seconds: 1), Sensors(lookingAt: "p_wall"))
        #expect(p.lastActions.isEmpty)
        p.send(.lookAt(target: "p_wall", seconds: 2), Sensors(lookingAt: "p_wall"))
        #expect(p.lastActions.contains(.showText(text: "きいろ", place: "p_wall", style: .glow)))
        #expect(p.lastActions.contains(.message(text: "壁に何か浮かび上がった…")))
        p.send(.answer(id: "q_d", text: "きいろ"))
        #expect(p.state.solved == ["q_a", "q_b", "q_c", "q_d"])

        // ターン2の謎はまだ答えられない
        p.send(.answer(id: "q_f", text: "たから"))
        #expect(!p.state.isSolved("q_f"))

        // 3. ターンの答え「うえみろ」 → ターン2の謎が出る
        p.send(.answer(id: "t1", text: "ウエミロ"))
        #expect(p.state.isSolved("t1"))
        #expect(p.state.flag("f_turn2_open"))
        #expect(p.state.currentTurn == "t2")
        #expect(p.engine.availableQuestions(in: p.state).map(\.id).suffix(2) == ["q_e", "q_f"])

        // 4. 天井を見ずに広げても動かない → 見ながら広げると q_e が解ける
        p.send(.pinch(target: "p_ceiling"))
        #expect(!p.state.isSolved("q_e"))
        p.send(.pinch(target: "p_ceiling"), Sensors(lookingAt: "p_ceiling"))
        #expect(p.lastActions.first == .magnify(text: "くつばこのなかをみよ", place: "p_ceiling"))
        #expect(p.state.isSolved("q_e"))
        #expect(p.lastOutputs.contains(.solved(id: "q_e")))

        // 5. 机の下の暗号 → ターンの答え → かけら 3 つ
        p.send(.answer(id: "q_f", text: "たから"))
        p.send(.answer(id: "t2", text: "たから"))
        #expect(p.state.inventory == ["i_star", "i_moon", "i_sun"])
        #expect(p.state.currentTurn == nil)
        // 大謎はまだ開いていない
        #expect(!p.engine.isAvailable("q_final", in: p.state))

        // 6. 鍵がないと宝箱は開かない
        p.send(.use(item: "i_key", target: "p_chest"))
        #expect(p.lastActions.isEmpty)

        // かけらを合わせて鍵に（順番は問わない）
        p.send(.combine(items: ["i_sun", "i_star", "i_moon"]))
        #expect(p.state.inventory == ["i_key"])
        #expect(p.lastActions.last == .message(text: "3つのかけらが合わさって鍵になった！"))

        // 鍵を宝箱に使う → 光る線 → 大謎が開く
        p.send(.use(item: "i_key", target: "p_chest"))
        #expect(p.lastActions == [
            .effect(effect: .open, place: "p_chest"),
            .drawLines(places: ["p_desk", "p_shelf", "p_clock", "p_wall"], close: false),
            .openQuestion(question: "q_final"),
        ])
        #expect(p.engine.isAvailable("q_final", in: p.state))

        // 大謎に「7」 → 脱出
        p.send(.answer(id: "q_final", text: "７"))
        #expect(p.lastActions.contains(.clear))
        #expect(p.state.cleared)
        #expect(p.state.mistakes == 1)
    }

    @Test("壁を見つめる仕掛けは何度でも動く")
    func lookRepeats() throws {
        var p = Player(try CourseIO.loadSampleCourse())
        p.send(.lookAt(target: "p_wall", seconds: 2))
        p.send(.lookAt(target: "p_wall", seconds: 2))
        #expect(p.lastActions.count == 2)
        #expect(p.state.visible.count == 1)
    }
}
