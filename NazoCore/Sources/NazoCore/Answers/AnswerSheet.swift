/// ターンの答えを書きこむ解答用紙（answers.md「解答用紙」）。
/// 小問の答えを 1 列ずつ縦に書き、取り出す文字が同じ行（矢印の行）に並ぶよう列をずらす。
public struct AnswerSheet: Equatable, Sendable {
    /// つなぎ方の 1 組＝ 1 列
    public struct Column: Equatable, Sendable {
        public var question: String
        /// 列の番号（1 始まり）。同じ小問から何文字も取るときは、どの列も同じ番号
        public var number: Int
        /// マスの数（正式な答えの文字数）
        public var length: Int
        /// 取り出す文字の位置（0 始まり）
        public var pick: Int
        /// 上に空ける行の数
        public var offset: Int
    }

    public let columns: [Column]
    /// 矢印の行（0 始まり）
    public let arrowRow: Int

    /// つなぎ方がないターンや、文字を取り出せないターンでは nil（ふつうの入力欄を使う）
    public init?(turn: Turn) {
        guard !turn.join.picks.isEmpty, (try? Answers.joined(turn)) != nil else { return nil }
        let top = turn.join.picks.map { $0.index - 1 }.max() ?? 0
        var order: [String] = []
        columns = turn.join.picks.map { p in
            if !order.contains(p.question) { order.append(p.question) }
            let official = turn.questions.first { $0.id == p.question }?.answers.first ?? ""
            return Column(question: p.question, number: order.firstIndex(of: p.question)! + 1,
                          length: Answers.letters(of: official).count, pick: p.index - 1, offset: top - (p.index - 1))
        }
        arrowRow = top
    }

    /// 書きこむ小問（列の順。重なりなし）
    public var questions: [String] {
        var list: [String] = []
        for c in columns where !list.contains(c.question) { list.append(c.question) }
        return list
    }

    /// 列に書いた文字。マスからはみ出した分は入らない
    public func letters(in column: Column, entries: [String: String]) -> [Character] {
        Array(Answers.letters(of: entries[column.question] ?? "").prefix(column.length))
    }

    /// 矢印の行を横に読んだ文字。空いているマスがあれば nil
    public func row(entries: [String: String]) -> String? {
        var result = ""
        for c in columns {
            let chars = letters(in: c, entries: entries)
            guard c.pick < chars.count else { return nil }
            result.append(chars[c.pick])
        }
        return result
    }
}
