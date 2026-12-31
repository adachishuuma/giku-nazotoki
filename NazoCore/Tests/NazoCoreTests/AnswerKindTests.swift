import Foundation
import Testing
@testable import NazoCore

@Suite("答えの種類（ことば・数字）")
struct AnswerKindTests {
    func course() -> Course {
        let qs = [
            Question(id: "q1", title: "A", prompt: Prompt(text: "a"), answers: ["つき"]),
            Question(id: "q2", title: "B", prompt: Prompt(text: "b"), answers: ["315"], answerKind: .number),
            Question(id: "q3", title: "C", prompt: Prompt(text: "c"), answers: ["なし"]),
        ]
        return Course(id: "x", title: "x", turns: [Turn(id: "t1", title: "ターン1", questions: qs, join: JoinRule([]), answers: [])],
                      finale: Finale(id: "q_final", title: "大謎", prompt: Prompt(text: "?"), answers: ["お"]))
    }

    @Test("数字が答えの小問は、ヒントの言葉の文字を割り当てず、つなぎ方にも使わない")
    func keywordSkipsNumbers() {
        var c = course()
        let ok = c.setTurnWord("t1", "つな")
        #expect(ok)
        #expect(c.turns[0].questions.count == 3)
        #expect(c.requiredLetter(for: "q1") == "つ")
        #expect(c.requiredLetter(for: "q2") == nil)
        #expect(c.requiredLetter(for: "q3") == "な")
        #expect(c.turns[0].join.picks.map(\.question) == ["q1", "q3"])
        #expect((try? Answers.joined(c.turns[0])) == "つな")
    }

    @Test("ことばの小問が足りなければ、ことばの小問を足す（数字の小問は数えない）")
    func addsWordQuestions() {
        var c = course()
        let ok = c.setTurnWord("t1", "つなぐ")
        #expect(ok)
        #expect(c.turns[0].keywordQuestions.count == 3)
        #expect(c.turns[0].questions.count == 4)
        let id = c.addNumberQuestion(to: "t1")
        #expect(c.question(id ?? "")?.effectiveAnswerKind == .number)
        #expect(c.turns[0].keywordQuestions.count == 3)
    }

    @Test("数字の答えの判定と、数字でない答えのエラー")
    func numberAnswers() {
        #expect(Answers.isNumber("０３１５"))
        #expect(!Answers.isNumber("3こ"))
        var c = course()
        c.turns[0].questions[1].answers = ["さん"]
        #expect(Validator.validate(c).errors.contains { $0.message.contains("数字でない文字") })
    }

    @Test("答えの種類は JSON で読み書きでき、前のデータ（なし）はことば")
    func coding() throws {
        let q = Question(id: "q", title: "t", prompt: Prompt(text: "p"), answers: ["12"], answerKind: .number)
        #expect(try JSONDecoder().decode(Question.self, from: JSONEncoder().encode(q)) == q)
        let old = try JSONDecoder().decode(Question.self, from: Data(#"{"id":"q","kind":"solve","title":"t","prompt":{"text":"p"},"answers":["a"],"hints":[]}"#.utf8))
        #expect(old.effectiveAnswerKind == .word)
        var f = Finale(id: "f", title: "大謎", prompt: Prompt(text: "p"), answers: ["1234"], answerKind: .number)
        f.place = nil
        #expect(f.asQuestion.effectiveAnswerKind == .number)
    }
}
