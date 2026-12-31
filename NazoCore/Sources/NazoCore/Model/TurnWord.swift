import Foundation

/// ヒントの言葉を先に決める作り方。
/// 先にヒントの言葉（例：つなげろ）を決めると、文字の数だけ小問を用意し、
/// i 番目の小問の答えから i 番目の文字（つ・な・げ・ろ）を取り出すように、つなぎ方を自動で合わせる。
/// 数字が答えの小問は、文字を取り出せないので数えない（キーワードに使うのは、ことばが答えの小問だけ）。
/// ヒントの言葉は答えではない。ターンの答え（answers）は、その言葉をヒントに解いて出てくるもの（例：光を結ぶと浮かぶ文字）。
extension Course {
    /// 合言葉に使える文字の数
    public static let turnWordLength = 2...6

    /// ヒントの言葉を決める。文字の数だけ小問をそろえる（足りなければ足し、まだ何も書いていない余りは消す）
    @discardableResult
    public mutating func setTurnWord(_ turnID: String, _ word: String) -> Bool {
        guard let ti = turns.firstIndex(where: { $0.id == turnID }), Answers.isHiragana(word) else { return false }
        let letters = Answers.letters(of: word)
        guard Self.turnWordLength.contains(letters.count) else { return false }
        // 前に答えとして入れていた同じ言葉は、答えから外す（ヒントの言葉は答えにしない）
        turns[ti].answers.removeAll { Answers.normalize($0) == Answers.normalize(word) || $0 == "こ" }
        turns[ti].clue = word
        // 足りない小問（ことばが答えの小問）を足す
        while turns[ti].questions.filter({ $0.effectiveAnswerKind == .word }).count < letters.count {
            let id = nextQuestionID()
            let n = turns.flatMap(\.questions).count
            let abc = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
            let title = "小問" + (n < abc.count ? String(abc[n]) : String(n + 1))
            turns[ti].questions.append(Question(id: id, title: title, prompt: Prompt(text: ""), answers: [], hints: []))
        }
        // 余った小問（ことばが答えの小問）は、まだ何も書いていなければ消す
        for q in turns[ti].questions.filter({ $0.effectiveAnswerKind == .word }).dropFirst(letters.count).reversed() where Self.isBlank(q) {
            removeQuestion(q.id)
        }
        fitJoinPicks()
        return true
    }

    /// この小問から取り出す文字（合言葉を先に決めたターンだけ）
    public func requiredLetter(for questionID: String) -> Character? {
        guard let t = turns.first(where: { $0.questions.contains { $0.id == questionID } }), let word = t.clue,
              let i = t.keywordQuestions.firstIndex(where: { $0.id == questionID }) else { return nil }
        let letters = Answers.letters(of: word)
        return i < letters.count ? letters[i] : nil
    }

    /// 合言葉を先に決めたターンの、つなぎ方を合わせる。
    /// i 番目の小問の答えに i 番目の文字があれば、その位置を取り出す（今の組がもう合っていれば変えない）
    public mutating func fitJoinPicks() {
        for ti in turns.indices {
            guard let word = turns[ti].clue else { continue }
            let letters = Answers.letters(of: word)
            let qs = turns[ti].keywordQuestions
            var picks: [JoinPick] = []
            for (i, ch) in letters.enumerated() where i < qs.count {
                let q = qs[i]
                let old = turns[ti].join.picks.indices.contains(i) ? turns[ti].join.picks[i] : nil
                if let old, old.question == q.id, (try? Answers.pick(from: q, index: old.index)) == ch {
                    picks.append(old)
                    continue
                }
                let found = q.answers.first.flatMap { Answers.letters(of: $0).firstIndex(of: ch) }
                picks.append(JoinPick(question: q.id, index: found.map { $0 + 1 } ?? 1))
            }
            turns[ti].join.picks = picks
        }
    }

    /// 小問を足す。ことばの答えの小問を足すと、ヒントの言葉の文字が足りなくなることがあるので、数字の小問だけ足せる
    @discardableResult
    public mutating func addNumberQuestion(to turnID: String) -> String? {
        guard let ti = turns.firstIndex(where: { $0.id == turnID }) else { return nil }
        let id = nextQuestionID()
        let n = turns.flatMap(\.questions).count
        let abc = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        let title = "小問" + (n < abc.count ? String(abc[n]) : String(n + 1))
        turns[ti].questions.append(Question(id: id, title: title, prompt: Prompt(text: ""), answers: [], hints: [], answerKind: .number))
        return id
    }

    private func nextQuestionID() -> String {
        let used = Set(allQuestions.map(\.id))
        var n = 1
        while used.contains("q_\(n)") { n += 1 }
        return "q_\(n)"
    }

    private static func isBlank(_ q: Question) -> Bool {
        q.prompt.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && q.answers.allSatisfy { $0.isEmpty }
    }
}

extension Turn {
    /// キーワード（ヒントの言葉・つなぐ答え）に使う小問。ことばが答えの小問だけ（数字が答えの小問は使わない）
    public var keywordQuestions: [Question] { questions.filter { $0.effectiveAnswerKind == .word } }
}
