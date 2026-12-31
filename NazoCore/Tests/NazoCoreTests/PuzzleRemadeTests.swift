import Testing
@testable import NazoCore

struct PuzzleRemadeTests {
    /// 一覧の手書きの紙（rule で描いたもの）も、新しい答えで作り直せる
    @Test func libraryCardFollowsAnswer() throws {
        let card = try #require(PuzzleLibrary.cards.first { $0.id == "flick" })
        #expect(card.draft.puzzle.recipe.kind == .rule)
        let d = try card.draft.puzzle.remade(answer: "きぼう")
        #expect(d.puzzle.matches(["きぼう"]))
    }

    /// 作った紙は、答えを変えると その答えの紙になる
    @Test func madePaperFollowsAnswer() throws {
        let p = try PuzzleMaker.make(PuzzleRecipe(.shift, answer: "ねこ")).puzzle
        #expect(try p.remade(answer: "かがみ").puzzle.matches(["かがみ"]))
    }

    /// 作れない答えなら、わけを返す
    @Test func explainsWhenImpossible() throws {
        let p = try PuzzleMaker.make(PuzzleRecipe(.sudoku, answer: "ねこ", size: 4)).puzzle
        #expect(throws: PuzzleError.self) { try p.remade(answer: "さくらんぼ") }
    }
}

struct PuzzleFollowsAnswerTests {
    /// 自分で考えて作るしかない紙を見分ける
    @Test func splitsSelfMade() throws {
        #expect(PuzzleKind.shift.followsAnswer)
        #expect(!PuzzleKind.kanjiSplit.followsAnswer)
        #expect(try #require(PuzzleLibrary.cards.first { $0.id == "flick" }).followsAnswer)
        #expect(try !#require(PuzzleLibrary.cards.first { $0.id == "katakana" }).followsAnswer)
    }
}
