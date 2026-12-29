import Foundation
import Testing
@testable import NazoCore

@Suite("解答用紙")
struct AnswerSheetTests {
    private func turn(_ answers: [String], _ picks: [(Int, Int)]) -> Turn {
        let qs = answers.enumerated().map { i, a in
            Question(id: "q\(i)", title: "小問\(i)", prompt: Prompt(text: ""), answers: [a])
        }
        return Turn(id: "t", title: "t", questions: qs,
                    join: JoinRule(picks.map { JoinPick(question: "q\($0.0)", index: $0.1) }), answers: [])
    }

    @Test("取り出す文字が矢印の行にそろう")
    func layout() throws {
        let sheet = try #require(AnswerSheet(turn: turn(["うんどう", "えんぴつ", "つみき", "きいろ"], [(0, 1), (1, 1), (2, 2), (3, 3)])))
        #expect(sheet.arrowRow == 2)
        #expect(sheet.columns.map(\.offset) == [2, 2, 1, 0])
        #expect(sheet.columns.map(\.length) == [4, 4, 3, 3])
        #expect(sheet.columns.map(\.number) == [1, 2, 3, 4])
        #expect(sheet.columns.allSatisfy { $0.offset + $0.pick == sheet.arrowRow })
    }

    @Test("全部書くと矢印の行がターンの答えになる。カタカナでもよい")
    func row() throws {
        let sheet = try #require(AnswerSheet(turn: turn(["うんどう", "えんぴつ", "つみき", "きいろ"], [(0, 1), (1, 1), (2, 2), (3, 3)])))
        var entries = ["q0": "うんどう", "q1": "エンピツ", "q2": "つみき", "q3": "きい"]
        #expect(sheet.row(entries: entries) == nil)
        entries["q3"] = "きいろ"
        #expect(sheet.row(entries: entries) == "うえみろ")
    }

    @Test("同じ小問から何文字も取ると、同じ番号の列が並ぶ")
    func sameQuestion() throws {
        let sheet = try #require(AnswerSheet(turn: turn(["たから"], [(0, 1), (0, 2), (0, 3)])))
        #expect(sheet.columns.map(\.number) == [1, 1, 1])
        #expect(sheet.questions == ["q0"])
        #expect(sheet.row(entries: ["q0": "たから"]) == "たから")
    }

    @Test("マスからはみ出した文字は入らない")
    func overflow() throws {
        let sheet = try #require(AnswerSheet(turn: turn(["きぼう"], [(0, 3)])))
        #expect(sheet.letters(in: sheet.columns[0], entries: ["q0": "きぼうだよ"]) == ["き", "ぼ", "う"])
    }

    @Test("マスの上と下の文。どちらもなければ、決まった文")
    func texts() throws {
        var t = turn(["つみき"], [(0, 1)])
        #expect(!t.sheetTexts.above.isEmpty && t.sheetTexts.below.isEmpty)
        t.clue = "つなげろ"
        #expect(!t.sheetTexts.below.isEmpty)
        t.promptBelow = "現れた一文字を言え"
        #expect(t.sheetTexts == ("", "現れた一文字を言え"))
        t.prompt = "小問の場所を"
        #expect(t.sheetTexts == ("小問の場所を", "現れた一文字を言え"))
        #expect(try JSONDecoder().decode(Turn.self, from: JSONEncoder().encode(t)) == t)
    }

    @Test("通し：マスに「つなげろ」→ 空中ペンで光を結ぶ（線の形か、浮かぶ文字が N）→ N と叫ぶとターンが解ける", arguments: ["", "N"])
    func shoutTheLetter(revealText: String) throws {
        var c = miniCourse(gimmicks: [], flags: [])
        c.places.append(Place(id: "p4", label: "p4", mode: .surface))
        c.turns[0].questions = ["つくえ", "はなび", "ひげ", "いろ"].enumerated().map { i, a in
            Question(id: "s\(i)", title: "小問\(i)", prompt: Prompt(text: "?"), answers: [a], place: "p\(i + 1)")
        }
        let id = c.turns[0].id
        let worded = c.setTurnWord(id, "つなげろ")
        c.turns[0].answers = ["N"]
        c.turns[0].prompt = "小問の場所を"
        c.turns[0].promptBelow = "現れた一文字を言え"
        c.setSpoken(true, for: id)
        let qs = c.turns[0].questions
        let connected = c.setTrail(Trail(order: qs.map(\.id), pen: true, afterTurn: id, revealText: revealText))
        // 線の形を答えにする（文字なし）設定は、作り直しても変わらない
        c.refreshReveals()
        #expect(c.trail?.revealText == revealText && c.trail?.afterTurn == id)
        #expect(worded && connected)
        let sheet = try #require(AnswerSheet(turn: c.turns[0]))
        #expect(sheet.row(entries: Dictionary(uniqueKeysWithValues: qs.map { ($0.id, $0.answers[0]) })) == "つなげろ")

        var p = Player(c)
        p.send(.start)
        for q in qs { p.send(.answer(id: q.id, text: q.answers[0])) }
        #expect(!p.state.isSolved(id))
        for q in qs { p.send(.use(item: ToolKind.airPen.itemID, target: q.place!)) }
        #expect(p.lastActions.contains(.drawLines(places: qs.compactMap(\.place), close: false)))
        #expect(p.lastActions.contains { if case .showText = $0 { true } else { false } } == !revealText.isEmpty)
        p.send(.speak(texts: ["つなげろ"]))
        #expect(!p.state.isSolved(id))
        p.send(.speak(texts: ["エヌ"]))
        #expect(p.state.isSolved(id))
    }

    @Test("つなぎ方がない・取り出せないターンでは作らない")
    func none() {
        #expect(AnswerSheet(turn: turn(["きぼう"], [])) == nil)
        #expect(AnswerSheet(turn: turn(["きぼう"], [(0, 4)])) == nil)
        #expect(AnswerSheet(turn: turn(["希望"], [(0, 1)])) == nil)
    }
}
