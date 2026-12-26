import Foundation

/// 数独。印のついたますの数字（か、数字に決めた文字）が答えになる。
public enum Sudoku {
    public static let sizes = [4, 6, 9]
    static let marks = ["①", "②", "③", "④", "⑤", "⑥", "⑦", "⑧", "⑨"]

    /// 太いわくの大きさ（たて, よこ）
    static func box(_ n: Int) -> (rows: Int, cols: Int) { n == 9 ? (3, 3) : n == 6 ? (2, 3) : (2, 2) }

    /// 解き方が何通りあるか（limit で打ち切る）。0 は空き。
    static func solve(_ grid: [Int], size n: Int, limit: Int, _ rng: inout PuzzleRandom) -> [[Int]] {
        let (br, bc) = box(n)
        var g = grid
        var rows = [Int](repeating: 0, count: n), cols = rows, boxes = rows
        func b(_ i: Int) -> Int { (i / n / br) * br + i % n / bc }
        for i in g.indices where g[i] > 0 {
            let bit = 1 << g[i]
            // 同じ数字がぶつかっていたら、解けない
            if (rows[i / n] | cols[i % n] | boxes[b(i)]) & bit != 0 { return [] }
            rows[i / n] |= bit; cols[i % n] |= bit; boxes[b(i)] |= bit
        }
        var found: [[Int]] = []
        func step(_ rng: inout PuzzleRandom) {
            // 入る数字がいちばん少ないますから
            var best = -1, bestOptions: [Int] = []
            for i in g.indices where g[i] == 0 {
                let used = rows[i / n] | cols[i % n] | boxes[b(i)]
                let options = (1...n).filter { used & (1 << $0) == 0 }
                if best < 0 || options.count < bestOptions.count { (best, bestOptions) = (i, options) }
                if options.count <= 1 { break }
            }
            guard best >= 0 else { found.append(g); return }
            for v in rng.shuffled(bestOptions) {
                let bit = 1 << v
                g[best] = v
                rows[best / n] |= bit; cols[best % n] |= bit; boxes[b(best)] |= bit
                step(&rng)
                g[best] = 0
                rows[best / n] &= ~bit; cols[best % n] &= ~bit; boxes[b(best)] &= ~bit
                if found.count >= limit { return }
            }
        }
        step(&rng)
        return found
    }

    /// 数独の正体：全部の数字・印のます・文字の表。自分で見せる数字を選ぶ画面でも使う。
    public struct Base: Equatable, Sendable {
        public var size: Int
        public var full: [Int]
        /// ①②… の順のます
        public var marked: [Int]
        /// 1, 2, 3… に当たる文字。答えが数字なら空
        public var key: [String]

        /// 見せる数字がこれだけのとき、答えが 1 つに決まるか
        public func isUnique(open: Set<Int>) -> Bool { Sudoku.isUnique(full, open.subtracting(marked), size) }
    }

    public static func base(_ recipe: PuzzleRecipe) throws(PuzzleError) -> Base {
        var rng = PuzzleRandom(recipe.seed)
        return try base(recipe, &rng)
    }

    private static func base(_ recipe: PuzzleRecipe, _ rng: inout PuzzleRandom) throws(PuzzleError) -> Base {
        let letters = Answers.letters(of: recipe.answer).map(String.init)
        let n = recipe.size ?? 4
        guard !letters.isEmpty else { throw PuzzleError("答えを入れてね") }
        guard sizes.contains(n) else { throw PuzzleError("数独の大きさは 4・6・9 です") }
        guard letters.count <= n else { throw PuzzleError("この大きさだと、答えは \(n)文字までです") }
        var key: [String] = []
        var digits = letters.compactMap { Int($0) }
        if digits.count == letters.count {
            guard digits.allSatisfy({ (1...n).contains($0) }) else { throw PuzzleError("この大きさで使える数字は 1〜\(n) です") }
        } else {
            guard Answers.isHiragana(letters.joined()) else { throw PuzzleError("答えは ひらがなか 数字で入れてね") }
            for l in letters where !key.contains(l) { key.append(l) }
            key = rng.shuffled(key + rng.shuffled(PuzzleMaker.order.filter { !key.contains($0) }).prefix(n - key.count))
            digits = letters.map { key.firstIndex(of: $0)! + 1 }
        }
        for _ in 0..<30 {
            let full = solve([Int](repeating: 0, count: n * n), size: n, limit: 1, &rng)[0]
            var marked: [Int] = []
            for d in digits {
                let spots = full.indices.filter { full[$0] == d && !marked.contains($0) }
                marked.append(spots[rng.next(spots.count)])
            }
            // 印のますは必ず空ける。それでも答えが 1 つに決まる並びを探す
            let base = Base(size: n, full: full, marked: marked, key: key)
            if base.isUnique(open: Set(full.indices)) { return base }
        }
        throw PuzzleError("うまく作れませんでした。「別の紙にする」を押してね")
    }

    static func blocks(_ recipe: PuzzleRecipe) throws(PuzzleError) -> (blocks: [PuzzleBlock], usesKey: Bool) {
        var rng = PuzzleRandom(recipe.seed)
        let base = try base(recipe, &rng)
        let (n, full, marked, key) = (base.size, base.full, base.marked, base.key)
        var shown = Set(full.indices).subtracting(marked)
        if let open = recipe.open {
            shown = Set(open).intersection(full.indices).subtracting(marked)
            guard isUnique(full, shown, n) else { throw PuzzleError("答えが 1つに決まりません。見せる数字を ふやしてね") }
        } else {
            let target = [4: 6, 6: 15, 9: 36][n]!
            for i in rng.shuffled(Array(full.indices)) where shown.count > target && shown.contains(i) {
                if isUnique(full, shown.subtracting([i]), n) { shown.remove(i) }
            }
        }
        let cells = full.indices.map { i in
            let m = marked.firstIndex(of: i)
            return PuzzleCell(shown.contains(i) ? String(full[i]) : nil, mark: m.map { marks[$0] }, tint: m == nil ? nil : true)
        }
        let (br, bc) = box(n)
        var blocks = [PuzzleBlock(rows: PuzzleMaker.wrapped(cells, n), style: .table, boxRows: br, boxCols: bc, input: n)]
        if !key.isEmpty {
            blocks.append(PuzzleBlock(rows: [(1...n).map { PuzzleCell(String($0)) }, key.map { PuzzleCell($0) }], style: .table))
        }
        return (blocks, !key.isEmpty)
    }

    private static func isUnique(_ full: [Int], _ shown: Set<Int>, _ n: Int) -> Bool {
        var rng = PuzzleRandom(0)
        return solve(full.indices.map { shown.contains($0) ? full[$0] : 0 }, size: n, limit: 2, &rng).count == 1
    }

    /// いま数字が見えているます（自分で見せる数字を選ぶときの、はじめの形）
    public static func openCells(of puzzle: Puzzle) -> [Int] {
        guard let cells = puzzle.blocks.first?.rows?.flatMap({ $0 }) else { return [] }
        return cells.indices.filter { cells[$0].text != nil }
    }
}
