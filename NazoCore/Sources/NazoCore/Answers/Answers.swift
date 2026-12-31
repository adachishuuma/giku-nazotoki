import Foundation

/// 答えの判定と文字の取り出し（answers.md）。
public enum Answers {
    /// 句読点・記号（NFKC のあと）。全角の ！？ は NFKC で半角になる。
    static let removedCharacters: Set<Character> = ["、", "。", "・", "!", "?", "！", "？", "「", "」"]

    /// 入力と正解を、比べられる形に整える。
    public static func normalize(_ text: String) -> String {
        // 1. NFKC
        var s = text.precomposedStringWithCompatibilityMapping
        // 2. 空白を消す（前後も途中も）
        s = String(s.filter { !$0.isWhitespace })
        // 3. カタカナ → ひらがな（ヴ → ゔ）
        s = katakanaToHiragana(s)
        // 4. 英字は小文字
        s = s.lowercased()
        // 5. 句読点・記号を消す
        s = String(s.filter { !removedCharacters.contains($0) })
        // 濁点を結合した形にそろえる
        return s.precomposedStringWithCanonicalMapping
    }

    static func katakanaToHiragana(_ s: String) -> String {
        var scalars = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            let v = u.value
            // ァ(30A1)〜ヶ(30F6)、ヽ(30FD) ヾ(30FE)。長音 ー(30FC) はそのまま。
            if (0x30A1...0x30F6).contains(v) || v == 0x30FD || v == 0x30FE,
               let h = Unicode.Scalar(v - 0x60) {
                scalars.append(h)
            } else {
                scalars.append(u)
            }
        }
        return String(scalars)
    }

    /// 入力が正解のどれかと一致するか
    public static func isCorrect(_ input: String, answers: [String]) -> Bool {
        let n = normalize(input)
        guard !n.isEmpty else { return false }
        return answers.contains { normalize($0) == n }
    }

    /// 見た目の 1 文字ずつに分ける（normalize したもの）
    public static func letters(of answer: String) -> [Character] {
        Array(normalize(answer))
    }

    /// ひらがな（と長音 ー）だけか。文字の取り出しに使えるのはこれだけ。
    public static func isHiragana(_ text: String) -> Bool {
        let n = normalize(text)
        guard !n.isEmpty else { return false }
        return n.unicodeScalars.allSatisfy { (0x3041...0x309F).contains($0.value) || $0.value == 0x30FC }
    }

    /// 数字（0〜9）だけか。数字の答えの小問で使う
    public static func isNumber(_ text: String) -> Bool {
        let n = normalize(text)
        return !n.isEmpty && n.unicodeScalars.allSatisfy { (0x30...0x39).contains($0.value) }
    }

    // MARK: - 文字の取り出し

    public enum PickError: Error, Equatable, Sendable {
        /// つなぎ方が指す小問がない
        case unknownQuestion(String)
        /// 小問に正解がない
        case noAnswer(question: String)
        /// 正式な答えがひらがなでない（漢字など）
        case notHiragana(question: String, answer: String)
        /// 文字の位置が 1〜答えの長さの外
        case indexOutOfRange(question: String, index: Int, length: Int)
    }

    /// 正式な答え（answers の最初）の index 文字目（1 始まり）。小さい字は大きくしない。
    public static func pick(from question: Question, index: Int) throws(PickError) -> Character {
        guard let official = question.answers.first else { throw .noAnswer(question: question.id) }
        guard isHiragana(official) else { throw .notHiragana(question: question.id, answer: official) }
        let chars = letters(of: official)
        guard (1...chars.count).contains(index) else {
            throw .indexOutOfRange(question: question.id, index: index, length: chars.count)
        }
        return chars[index - 1]
    }

    /// つなぎ方からターンの答えを計算する。小問はそのターンの中から探す。
    public static func joined(_ turn: Turn) throws(PickError) -> String {
        var result = ""
        for p in turn.join.picks {
            guard let q = turn.questions.first(where: { $0.id == p.question }) else {
                throw .unknownQuestion(p.question)
            }
            result.append(try pick(from: q, index: p.index))
        }
        return result
    }

    /// 計算したつなぎ方の答えが、ターンの正式な答え（ヒントの言葉があるターンでは、その言葉）と同じか
    public static func joinMatchesOfficial(_ turn: Turn) -> Bool {
        guard let official = turn.clue ?? turn.answers.first, let j = try? joined(turn) else { return false }
        return normalize(official) == j
    }
}
