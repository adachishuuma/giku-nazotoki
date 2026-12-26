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

    @Test("つなぎ方がない・取り出せないターンでは作らない")
    func none() {
        #expect(AnswerSheet(turn: turn(["きぼう"], [])) == nil)
        #expect(AnswerSheet(turn: turn(["きぼう"], [(0, 4)])) == nil)
        #expect(AnswerSheet(turn: turn(["希望"], [(0, 1)])) == nil)
    }
}
