import Foundation

/// 答えのことばから暗号の紙を作る。
public enum PuzzleMaker {
    public static func make(_ recipe: PuzzleRecipe) throws(PuzzleError) -> PuzzleDraft {
        let answer = recipe.answer.trimmingCharacters(in: .whitespacesAndNewlines)
        let letters = Answers.letters(of: answer).map(String.init)
        guard !letters.isEmpty else { throw PuzzleError("答えを入れてね") }
        if recipe.kind.isNumeric {
            guard letters.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { throw PuzzleError("答えは 数字で入れてね") }
        } else if recipe.kind != .sudoku, recipe.kind != .rule {
            guard Answers.isHiragana(answer) else { throw PuzzleError("答えは ひらがなで入れてね") }
            guard letters.count <= 8 else { throw PuzzleError("答えは 8文字までにしてね") }
        }
        var rng = PuzzleRandom(recipe.seed)
        let blocks: [PuzzleBlock]
        let text: String
        let hints: [String]
        switch recipe.kind {
        case .pictures:
            blocks = try pictures(letters, &rng)
            text = "色のついた ますが、なにかを かたっている…"
            hints = ["絵の名前を、ますに 1文字ずつ 入れてみよう", "色のついた ますの文字を、上から順に読もう"]
        case .shift:
            let steps = [1, -1, 2, -2][rng.next(4)]
            blocks = try examples(letters, &rng) { (l) throws(PuzzleError) in try shift(l, by: steps) }
            text = "海賊が ことばを すりかえた。もとの ことばは なに？"
            hints = ["絵の名前と、右の文字を くらべてみよう。あいうえお の順番が カギ",
                     "絵の名前の文字を、五十音で \(abs(steps))つ \(steps > 0 ? "あとの" : "前の")文字に かえてある。？は ぎゃくに もどそう"]
        case .address:
            blocks = try examples(letters, &rng) { (l) throws(PuzzleError) in try address(l) }
            text = "この数字は、ことばの 住所らしい。"
            hints = ["五十音の表を ノートに書いてみよう", "左の数字は「あかさたな…」の何番目か、右の数字は「あいうえお」の何番目か"]
        case .rooms:
            blocks = try rooms(letters, &rng)
            text = "文字たちは、それぞれ 部屋に すんでいる。"
            hints = ["下の形と 同じかべの部屋を、上の図から さがそう", "たとえば、かべが 4つなら まんなかの部屋。点があるかも 見てね"]
        case .arrows:
            blocks = try arrows(letters, &rng)
            text = "★から はじまる 冒険の きろく。"
            hints = ["★の文字が 1文字目。矢印は すすむ向き", "矢印 1つで 1ます すすむ。とまった ますの文字を 順に読もう"]
        case .maze:
            blocks = try maze(letters, size: recipe.size ?? 6, &rng)
            text = "入り口から 旗まで。正しい道だけが 真実を かたる。"
            hints = ["行き止まりの文字は にせものだよ", "▶から 🏁まで 線を引いて、通った文字を 順に読もう"]
        case .tanuki:
            let (row, sign, removed) = try tanuki(letters, &rng)
            blocks = [PuzzleBlock(rows: wrapped(row.map { PuzzleCell($0) }, 7), style: .plain), PuzzleBlock(text: sign)]
            text = "だれかから 手紙が とどいた。"
            hints = ["さいごの行が あやしい。声に出して 読んでみよう", "「\(removed)」を ぜんぶ ぬいて読もう"]
        case .sudoku:
            let s = try Sudoku.blocks(recipe)
            blocks = s.blocks
            let n = recipe.size ?? 4
            text = "① から順に、かくれた \(s.usesKey ? "ことば" : "数字")を 読みとれ。"
            hints = ["たて・よこ・太いわくの中に、1から\(n)の数字が 1つずつ入るよ",
                     s.usesKey ? "印のついた ますの数字を、下の表で 文字にかえよう" : "印のついた ますの数字を、①から順に ならべよう"]
        case .rule:
            let rows = (recipe.examples ?? []).filter { !$0.left.isBlank && !$0.right.isBlank }
            guard rows.count >= 2 else { throw PuzzleError("例を 2つ以上 書いてね（ルールに気づけるように）") }
            guard let ask = recipe.ask, !ask.isBlank else { throw PuzzleError("さいごに聞くことを 書いてね") }
            blocks = rows.map { PuzzleBlock(text: "\($0.left) → \($0.right)") } + [PuzzleBlock(text: "\(ask) → ？")]
            text = "ルールを 見つけろ。"
            hints = ["左と右を くらべて、なにが かわったか 見てみよう"]
        default:
            (blocks, text, hints) = try pattern(recipe, letters, &rng)
        }
        var saved = recipe
        saved.answer = answer
        return PuzzleDraft(puzzle: Puzzle(recipe: saved, blocks: blocks), text: text, hints: hints)
    }

    // MARK: - 絵の名前

    static let words: [(emoji: String, name: String)] = [
        ("🍎", "りんご"), ("🍓", "いちご"), ("🍇", "ぶどう"), ("🍌", "ばなな"), ("🍊", "みかん"), ("🍉", "すいか"), ("🍑", "もも"),
        ("🥕", "にんじん"), ("🍅", "とまと"), ("🍞", "ぱん"), ("🥚", "たまご"), ("🧀", "ちーず"), ("🍙", "おにぎり"), ("🍰", "けーき"),
        ("🍩", "どーなつ"), ("🍜", "らーめん"), ("🍕", "ぴざ"), ("🍋", "れもん"), ("🍈", "めろん"), ("🌰", "くり"), ("🍆", "なす"),
        ("🍄", "きのこ"), ("🎃", "かぼちゃ"), ("🐶", "いぬ"), ("🐱", "ねこ"), ("🐰", "うさぎ"), ("🐻", "くま"), ("🐼", "ぱんだ"),
        ("🐵", "さる"), ("🐷", "ぶた"), ("🐮", "うし"), ("🐴", "うま"), ("🐯", "とら"), ("🦁", "らいおん"), ("🐘", "ぞう"),
        ("🦒", "きりん"), ("🐧", "ぺんぎん"), ("🐸", "かえる"), ("🐢", "かめ"), ("🐍", "へび"), ("🐙", "たこ"), ("🦑", "いか"),
        ("🦀", "かに"), ("🐬", "いるか"), ("🐤", "ひよこ"), ("🐝", "はち"), ("🐜", "あり"), ("🐌", "かたつむり"), ("🐊", "わに"),
        ("🐨", "こあら"), ("🦍", "ごりら"), ("🐑", "ひつじ"), ("🦓", "しまうま"), ("🐭", "ねずみ"), ("🦖", "きょうりゅう"),
        ("🌸", "さくら"), ("🌻", "ひまわり"), ("🌷", "ちゅーりっぷ"), ("🌙", "つき"), ("⭐️", "ほし"), ("☂️", "かさ"), ("👓", "めがね"),
        ("⏰", "とけい"), ("🔑", "かぎ"), ("✂️", "はさみ"), ("✏️", "えんぴつ"), ("🚗", "くるま"), ("✈️", "ひこうき"),
        ("🚲", "じてんしゃ"), ("🚀", "ろけっと"), ("🚢", "ふね"), ("🎹", "ぴあの"), ("🥁", "たいこ"), ("👟", "くつ"), ("🎩", "ぼうし"),
        ("🧤", "てぶくろ"), ("⛄️", "ゆきだるま"), ("🏠", "いえ"), ("🪑", "いす"), ("📺", "てれび"), ("☎️", "でんわ"), ("🎈", "ふうせん"),
        ("🤖", "ろぼっと"), ("👻", "おばけ"), ("👹", "おに"), ("👺", "てんぐ"), ("🧔", "ひげ"), ("🎁", "ぷれぜんと"), ("🕯️", "ろうそく"),
        ("📮", "ぽすと"), ("🛝", "すべりだい"), ("🍚", "ごはん"), ("🧦", "くつした"), ("⛰️", "やま"), ("🐞", "てんとうむし"),
    ]

    private static func pictures(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> [PuzzleBlock] {
        var used: Set<String> = [letters.joined()]
        var picks: [(emoji: String, name: [String], index: Int)] = []
        for l in letters {
            let all = words.filter { $0.name.contains(l) && $0.name != letters.joined() }
            guard !all.isEmpty else { throw PuzzleError("「\(l)」が入った絵が ありません。ほかの紙を えらんでね") }
            let fresh = all.filter { !used.contains($0.name) }
            let from = fresh.isEmpty ? all : fresh
            let w = from[rng.next(from.count)]
            used.insert(w.name)
            let name = w.name.map(String.init)
            let spots = name.indices.filter { name[$0] == l }
            picks.append((w.emoji, name, spots[rng.next(spots.count)]))
        }
        let width = picks.map(\.name.count).max() ?? 0
        let rows = picks.map { p in
            [PuzzleCell(p.emoji)] + (0..<width).map { i in
                i < p.name.count ? PuzzleCell(tint: i == p.index ? true : nil, edges: "trbl") : PuzzleCell()
            }
        }
        return [PuzzleBlock(rows: rows, style: .tiles)]
    }

    // MARK: - 五十音

    /// 表の形のままの五十音（空きは空白）
    static let table = ["あいうえお", "かきくけこ", "さしすせそ", "たちつてと", "なにぬねの", "はひふへほ", "まみむめも", "や ゆ よ", "らりるれろ", "わ   を", "ん"]
    static let order = table.joined().filter { $0 != " " }.map(String.init)

    /// 濁点を分ける：「ご」→「こ」と「゛」
    static func split(_ letter: String) throws(PuzzleError) -> (base: String, mark: String) {
        let u = Array(letter.decomposedStringWithCanonicalMapping.unicodeScalars)
        let base = String(u[0])
        guard order.contains(base) else { throw PuzzleError("小さい字と のばす音（ー）は、この紙では使えません。ほかの紙を えらんでね") }
        return (base, u.count < 2 ? "" : u[1].value == 0x3099 ? "゛" : "゜")
    }

    static func shift(_ letter: String, by n: Int) throws(PuzzleError) -> String {
        let (base, mark) = try split(letter)
        let i = order.firstIndex(of: base)!
        let moved = order[(i + n + order.count) % order.count]
        guard !mark.isEmpty else { return moved }
        // くっつけた字があればそれを使う（か＋゛→が）。なければ「な゛」のように並べる
        let joined = (moved + (mark == "゛" ? "\u{3099}" : "\u{309A}")).precomposedStringWithCanonicalMapping
        return joined.unicodeScalars.count == 1 ? joined : moved + mark
    }

    static func address(_ letter: String) throws(PuzzleError) -> String {
        let (base, mark) = try split(letter)
        let col = table.firstIndex { $0.contains(base) }!
        let row = Array(table[col]).firstIndex(of: Character(base))!
        return "\(col + 1)-\(row + 1)\(mark)"
    }

    /// 絵で例を 3 つ見せてから、答えを暗号で出す
    static func examples(_ letters: [String], _ rng: inout PuzzleRandom,
                                 _ encode: (String) throws(PuzzleError) -> String) throws(PuzzleError) -> [PuzzleBlock] {
        var code: [PuzzleCell] = []
        for l in letters { code.append(PuzzleCell(try encode(l), edges: "b")) }
        let easy = rng.shuffled(words.filter { w in
            (2...3).contains(w.name.count) && w.name != letters.joined() && w.name.allSatisfy { order.contains(String($0)) }
        }).prefix(3)
        var rows: [[PuzzleCell]] = []
        for w in easy {
            var r = [PuzzleCell(w.emoji), PuzzleCell("＝")]
            for l in w.name { r.append(PuzzleCell(try encode(String(l)))) }
            while r.count < 5 { r.append(PuzzleCell()) }
            rows.append(r)
        }
        return [PuzzleBlock(rows: rows, style: .plain), PuzzleBlock(text: "では、これは？"), PuzzleBlock(rows: wrapped(code, 5), style: .tiles)]
    }

    // MARK: - 部屋の記号

    private static func rooms(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> [PuzzleBlock] {
        var distinct: [String] = []
        for l in letters where !distinct.contains(l) { distinct.append(l) }
        let houses = distinct.count > 6 ? 2 : 1
        let fill = rng.shuffled(order.filter { !distinct.contains($0) }).prefix(houses * 9 - distinct.count)
        let all = rng.shuffled(distinct + fill)
        func edges(_ i: Int) -> String {
            let (r, c) = (i % 9 / 3, i % 3)
            return (r > 0 ? "t" : "") + (c < 2 ? "r" : "") + (r < 2 ? "b" : "") + (c > 0 ? "l" : "")
        }
        var blocks: [PuzzleBlock] = []
        for h in 0..<houses {
            let rows = (0..<3).map { r in
                (0..<3).map { c in
                    let i = h * 9 + r * 3 + c
                    return PuzzleCell(all[i], mark: h == 1 ? "●" : nil, edges: edges(i))
                }
            }
            blocks.append(PuzzleBlock(rows: rows, style: .plain))
        }
        let code = letters.map { l in
            let i = all.firstIndex(of: l)!
            return PuzzleCell(mark: i >= 9 ? "●" : nil, edges: edges(i))
        }
        return blocks + [PuzzleBlock(text: "▼"), PuzzleBlock(rows: wrapped(code, 5), style: .tiles)]
    }

    // MARK: - 矢印

    private static func arrows(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> [PuzzleBlock] {
        guard letters.count >= 2 else { throw PuzzleError("答えは 2文字以上にしてね") }
        let n = 4
        let moves = [("↑", -1, 0), ("→", 0, 1), ("↓", 1, 0), ("←", 0, -1)]
        var path: [Int] = []
        var signs: [String] = []
        // 行き止まりになったら、はじめからやり直す
        repeat {
            path = [rng.next(n * n)]
            signs = []
            while path.count < letters.count {
                let (r, c) = (path.last! / n, path.last! % n)
                let open = moves.filter { m in
                    (0..<n).contains(r + m.1) && (0..<n).contains(c + m.2) && !path.contains((r + m.1) * n + c + m.2)
                }
                guard !open.isEmpty else { break }
                let m = open[rng.next(open.count)]
                path.append((r + m.1) * n + c + m.2)
                signs.append(m.0)
            }
        } while path.count < letters.count
        var cells = (0..<n * n).map { _ in PuzzleCell(order[rng.next(order.count)]) }
        for (i, p) in path.enumerated() { cells[p] = PuzzleCell(letters[i], mark: i == 0 ? "★" : nil) }
        return [PuzzleBlock(rows: wrapped(cells, n), style: .table), PuzzleBlock(text: (["★"] + signs).joined(separator: " "))]
    }

    // MARK: - 迷路

    private static func maze(_ letters: [String], size n: Int, _ rng: inout PuzzleRandom) throws(PuzzleError) -> [PuzzleBlock] {
        guard (6...8).contains(n) else { throw PuzzleError("迷路の大きさは 6〜8 です") }
        let moves = [("t", "b", -1, 0), ("r", "l", 0, 1), ("b", "t", 1, 0), ("l", "r", 0, -1)]
        while true {
            // 穴掘り：道は必ず 1 本につながる
            var walls = [Set<String>](repeating: ["t", "r", "b", "l"], count: n * n)
            var parent = [Int](repeating: -1, count: n * n)
            var seen: Set<Int> = [0]
            var stack = [0]
            while let at = stack.last {
                let (r, c) = (at / n, at % n)
                let open = moves.filter { m in
                    (0..<n).contains(r + m.2) && (0..<n).contains(c + m.3) && !seen.contains((r + m.2) * n + c + m.3)
                }
                guard !open.isEmpty else { stack.removeLast(); continue }
                let m = open[rng.next(open.count)]
                let to = (r + m.2) * n + c + m.3
                walls[at].remove(m.0)
                walls[to].remove(m.1)
                parent[to] = at
                seen.insert(to)
                stack.append(to)
            }
            var path = [n * n - 1]
            while let p = path.last, p != 0 { path.append(parent[p]) }
            path.reverse()
            let inner = Array(path.dropFirst().dropLast())
            // 正しい道が短すぎても、長すぎても（にせの文字が置けない）やり直す
            guard inner.count >= letters.count, path.count <= n * n * 3 / 4 else { continue }
            var texts = [String?](repeating: nil, count: n * n)
            for (i, l) in letters.enumerated() { texts[inner[(i * 2 + 1) * inner.count / (letters.count * 2)]] = l }
            let off = rng.shuffled((0..<n * n).filter { !path.contains($0) })
            for i in off.prefix(max(letters.count + 1, off.count / 2)) { texts[i] = order[rng.next(order.count)] }
            texts[0] = "▶"
            texts[n * n - 1] = "🏁"
            let cells = (0..<n * n).map { i in
                PuzzleCell(texts[i], edges: ["t", "r", "b", "l"].filter { walls[i].contains($0) }.joined())
            }
            return [PuzzleBlock(rows: wrapped(cells, n), style: .plain, input: 0)]
        }
    }

    // MARK: - たぬき

    private static func tanuki(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> ([String], String, String) {
        let choices = [("た", "🦝 たぬき より"), ("け", "✉️ けぬき と いっしょに おくります")]
        guard let (extra, sign) = choices.first(where: { !letters.contains($0.0) }) else {
            throw PuzzleError("「た」と「け」が 両方入った答えは 使えません")
        }
        var row = letters
        for _ in 0..<max(3, letters.count) { row.insert(extra, at: rng.next(row.count + 1)) }
        return (row, sign, extra)
    }

    static func wrapped(_ cells: [PuzzleCell], _ n: Int) -> [[PuzzleCell]] {
        stride(from: 0, to: cells.count, by: n).map { Array(cells[$0..<min($0 + n, cells.count)]) }
    }
}

extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
