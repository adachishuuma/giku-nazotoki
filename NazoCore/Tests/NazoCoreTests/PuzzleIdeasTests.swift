import Testing
@testable import NazoCore

@Suite("答えから出す、紙のおすすめ")
struct PuzzleIdeasTests {
    @Test("おすすめした紙は全部作れて、解くとその答えになる", arguments: ["つり", "すな", "ゆげ", "ふろ", "たまご", "ほし", "13", "725", "5"])
    func works(answer: String) throws {
        let list = PuzzleMaker.ideas(for: answer)
        #expect(!list.isEmpty && Set(list.map(\.kind)).count == list.count)
        for r in list {
            let d = try PuzzleMaker.make(r)
            #expect(d.puzzle.matches([answer]), "\(r.kind)")
        }
    }

    @Test("ひらがなの答えに数字の紙は出さず、数字の答えにひらがなの紙は出さない")
    func split() {
        #expect(PuzzleMaker.ideas(for: "つり").allSatisfy { !$0.kind.isNumeric })
        #expect(PuzzleMaker.ideas(for: "つり").count >= 5)
        #expect(PuzzleMaker.ideas(for: "13").allSatisfy { $0.kind.isNumeric || $0.kind == .sudoku })
        #expect(PuzzleMaker.ideas(for: " ").isEmpty && PuzzleMaker.ideas(for: "宝箱").isEmpty)
    }

    @Test("ことばの例には、その文字が入っている")
    func words() {
        for l in "つなげろうえみ" {
            let w = PuzzleMaker.answerWords(containing: l)
            #expect(w.count <= 6 && w.allSatisfy { $0.name.contains(l) && Answers.isHiragana($0.name) }, "\(l)")
        }
        // 作る画面ですすめる「ヒントの言葉」は、どの文字にも答えの例がある
        for l in "つなげろおおごえうえみろ" { #expect(!PuzzleMaker.answerWords(containing: l).isEmpty, "\(l)") }
    }

    @Test("候補を出すのは速い（画面が止まらない）")
    func fast() {
        let t = ContinuousClock().measure { for a in ["つり", "たまご", "せんぷうき"] { _ = PuzzleMaker.ideas(for: a) } }
        #expect(t < .seconds(1), "\(t)")
        print("ideas:", t)
    }
}
