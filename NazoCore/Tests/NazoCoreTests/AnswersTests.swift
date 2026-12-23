import Testing
@testable import NazoCore

@Suite("M1 答えの判定と文字の取り出し")
struct AnswersTests {
    @Test("全角・半角・カタカナ・空白の混ざった入力が正解になる", arguments: [
        "えんぴつ", "エンピツ", "ｴﾝﾋﾟﾂ", " え ん　ぴつ ", "鉛筆", "えんぴつ！", "「えんぴつ」。",
    ])
    func normalizeMatches(input: String) {
        #expect(Answers.isCorrect(input, answers: ["えんぴつ", "鉛筆"]))
    }

    @Test("英数字は半角・小文字にそろう")
    func latin() {
        #expect(Answers.normalize("ＡＢＣ　７") == "abc7")
        #expect(Answers.isCorrect("７", answers: ["7", "なな"]))
    }

    @Test("ヴ は ゔ、長音はそのまま")
    func vu() {
        #expect(Answers.normalize("ヴァイオリン") == "ゔぁいおりん")
        #expect(Answers.normalize("ケーキ") == "けーき")
    }

    @Test("違う答え・空の入力はまちがい")
    func wrong() {
        #expect(!Answers.isCorrect("えんぴ", answers: ["えんぴつ"]))
        #expect(!Answers.isCorrect("  ", answers: ["えんぴつ"]))
    }

    private func q(_ id: String, _ answer: String) -> Question {
        Question(id: id, title: id, prompt: Prompt(text: ""), answers: [answer])
    }

    @Test("濁点付きの文字・小さい字・長音を含む答えでの取り出し")
    func pickSpecial() throws {
        #expect(try Answers.pick(from: q("a", "かがみ"), index: 2) == "が")
        // 分解した濁点（か + ゛）でも 1 文字
        #expect(try Answers.pick(from: q("b", "か\u{3099}み"), index: 1) == "が")
        #expect(try Answers.pick(from: q("c", "きっぷ"), index: 2) == "っ")
        #expect(try Answers.pick(from: q("d", "ケーキ"), index: 2) == "ー")
        #expect(try Answers.pick(from: q("e", "ちゃいろ"), index: 2) == "ゃ")
    }

    @Test("index が答えの長さを超えたらエラー")
    func outOfRange() {
        #expect(throws: Answers.PickError.indexOutOfRange(question: "a", index: 4, length: 3)) {
            try Answers.pick(from: q("a", "きぼう"), index: 4)
        }
        #expect(throws: Answers.PickError.indexOutOfRange(question: "a", index: 0, length: 3)) {
            try Answers.pick(from: q("a", "きぼう"), index: 0)
        }
    }

    @Test("漢字の答えは取り出しに使えない")
    func kanji() {
        #expect(throws: Answers.PickError.notHiragana(question: "a", answer: "希望")) {
            try Answers.pick(from: q("a", "希望"), index: 1)
        }
    }

    @Test("見本の うえみろ が計算で出る")
    func sampleJoin() throws {
        let c = try CourseIO.loadSampleCourse()
        #expect(try Answers.joined(c.turns[0]) == "うえみろ")
        #expect(try Answers.joined(c.turns[1]) == "たから")
        #expect(Answers.joinMatchesOfficial(c.turns[0]))
        #expect(Answers.joinMatchesOfficial(c.turns[1]))
    }

    @Test("つなぎ方が知らない小問を指したらエラー")
    func unknownQuestion() {
        let t = Turn(id: "t", title: "t", questions: [q("a", "あい")], join: JoinRule([JoinPick(question: "z", index: 1)]), answers: ["あ"])
        #expect(throws: Answers.PickError.unknownQuestion("z")) { try Answers.joined(t) }
    }
}
