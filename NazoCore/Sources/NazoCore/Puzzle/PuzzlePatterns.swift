import Foundation

extension PuzzleCard {
    /// 一覧の手書きの謎と、同じ仕組みで作れる種類（一覧の id → 種類）
    private static let makers: [String: PuzzleKind] = [
        "dice": .dice, "spiral": .spiral, "clock": .clock, "fukase": .numbers, "shiritori": .shiritori, "select": .leftover,
        "zodiac": .zodiac, "strokes": .strokes, "flick": .flick, "fraction": .fraction, "missing": .missing, "chests": .chests, "safe": .safe,
        "wado": .jukugo, "kanjicalc": .kanjiSum, "katakana": .kanjiSplit, "sequences": .sequences, "letter": .letter,
    ]

    /// 「答えを変える」で開く作り方。今の正解で作れるならそれを、だめなら元の謎の答えを入れておく。答えを変えられない謎は nil
    public func remake(current: String) -> PuzzleRecipe? {
        var r = draft.puzzle.recipe
        if r.kind == .rule {
            guard let kind = Self.makers[id] else { return nil }
            r = PuzzleRecipe(kind, answer: draft.answer)
            // 答え「きた」だけでは作れないので、もとの なぞなぞを入れておく
            if kind == .letter { r.ask = "みなみの ぎゃくは、どっち？" }
        }
        var mine = r
        mine.answer = current
        mine.ask = nil
        return (try? PuzzleMaker.make(mine)) == nil ? r : mine
    }
}

/// 謎の一覧（PuzzleLibrary）と同じ仕組みを、どんな答えでも作れるようにしたもの。
extension PuzzleMaker {
    typealias Paper = (blocks: [PuzzleBlock], text: String, hints: [String])

    static func pattern(_ recipe: PuzzleRecipe, _ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        switch recipe.kind {
        case .spiral: try spiral(letters, ask: recipe.ask)
        case .numbers: try numbers(letters, &rng)
        case .shiritori: try shiritori(letters, &rng)
        case .leftover: try leftover(letters, &rng)
        case .flick:
            (try examples(letters, &rng) { (l) throws(PuzzleError) in try flick(l) },
             "いつもの 板の上で、ゆびを すべらせろ。",
             ["スマホで ひらがなを 打つときを 思い出そう",
              "数字は キーの場所（1は「あ」、2は「か」、0は「わ」）、矢印は フリックの むき。●は そのまま おす"])
        case .fraction: try fraction(letters, &rng)
        case .missing: try missing(letters, &rng)
        case .chests: try chests(letters, &rng)
        case .jukugo: try jukugoPaper(recipe)
        case .kanjiSum: try kanjiSum(recipe, letters, &rng)
        case .kanjiSplit: try kanjiSplit(recipe, letters, &rng)
        case .sequences: try sequences(letters, &rng)
        case .letter: try letter(recipe, letters, &rng)
        case .dice: try dice(letters, &rng)
        case .clock: try clock(letters, &rng)
        case .zodiac: try zodiac(letters, &rng)
        case .strokes: try strokes(letters, &rng)
        case .safe: try safe(letters, &rng)
        case .pictures, .shift, .address, .rooms, .arrows, .maze, .tanuki, .sudoku, .rule:
            preconditionFailure("PuzzleMaker.make で作る種類")
        }
    }

    // MARK: - ことばの答え

    /// 左上から時計回りに、まんなかまで進む順番
    static func spiralOrder(_ n: Int) -> [Int] {
        var (top, bottom, left, right) = (0, n - 1, 0, n - 1)
        var out: [Int] = []
        while top <= bottom, left <= right {
            for c in left...right { out.append(top * n + c) }
            top += 1
            if top <= bottom { for r in top...bottom { out.append(r * n + right) } }
            right -= 1
            if top <= bottom, left <= right { for c in (left...right).reversed() { out.append(bottom * n + c) } }
            bottom -= 1
            if top <= bottom, left <= right { for r in (top...bottom).reversed() { out.append(r * n + left) } }
            left += 1
        }
        return out
    }

    /// ask（なぞなぞの文）があればそれを、なければ「こたえは○○」を、うずまきに書く
    private static func spiral(_ letters: [String], ask: String?) throws(PuzzleError) -> Paper {
        let question = (ask ?? "").filter { !$0.isWhitespace && $0 != "？" && $0 != "?" }.map(String.init)
        let line = question.isEmpty ? "こたえは".map(String.init) + letters : question + ["？"]
        guard line.count <= 25 else { throw PuzzleError("なぞなぞの文は 24文字までにしてね") }
        let n = line.count <= 9 ? 3 : line.count <= 16 ? 4 : 5
        var cells = [PuzzleCell](repeating: PuzzleCell("★"), count: n * n)
        for (i, at) in spiralOrder(n).enumerated() where i < line.count { cells[at] = PuzzleCell(line[i]) }
        return ([PuzzleBlock(rows: wrapped(cells, n), style: .table), PuzzleBlock(text: "🐌")],
                "かたつむりのように、ぐるりと 読め。",
                ["左上から、外がわを ぐるっと 回って まんなかへ",
                 question.isEmpty ? "はじめの 4文字は「こたえは」。★は 読まなくて いいよ" : "「\(question.joined())？」と 書いてあるよ"])
    }

    static func circled(_ n: Int) -> String {
        String(UnicodeScalar(UInt32(n <= 20 ? 0x2460 + n - 1 : 0x3251 + n - 21))!)
    }

    /// 絵の名前から番号の文字をつきとめる
    private static func numbers(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        var rest = Set(letters)
        var picks: [(emoji: String, name: String)] = []
        let all = rng.shuffled(words.filter { $0.name != letters.joined() })
        while let l = letters.first(where: { rest.contains($0) }) {
            // 足りない文字が多く入っていて、短い名前から
            func score(_ w: (emoji: String, name: String)) -> Int { rest.filter { w.name.contains($0) }.count * 3 - w.name.count }
            guard let w = all.filter({ $0.name.contains(l) }).max(by: { score($0) < score($1) }) else {
                throw PuzzleError("「\(l)」が入った絵が ありません。ほかの紙を えらんでね")
            }
            picks.append(w)
            rest.subtract(w.name.map(String.init))
        }
        // 絵が 1 つだけだと、すぐ分かってしまう
        for w in all where picks.count < 3 && w.name.count <= 3 && !picks.contains(where: { $0.name == w.name }) { picks.append(w) }
        picks = rng.shuffled(picks)
        var ids: [String: Int] = [:]
        for l in picks.flatMap({ $0.name.map(String.init) }) where ids[l] == nil { ids[l] = ids.count + 1 }
        let width = picks.map(\.name.count).max()!
        let rows = picks.map { p in
            [PuzzleCell(p.emoji), PuzzleCell("＝")] + p.name.map { PuzzleCell(circled(ids[String($0)]!)) }
                + [PuzzleCell](repeating: PuzzleCell(), count: width - p.name.count)
        }
        return ([PuzzleBlock(rows: rows, style: .plain), PuzzleBlock(text: letters.map { circled(ids[$0]!) }.joined() + " ＝ ？")],
                "おなじ番号には、おなじ文字が 入る。",
                ["絵の名前を、1文字ずつ 番号に あてはめよう", "\(picks[0].emoji) は「\(picks[0].name)」。\(circled(1))は「\(picks[0].name.first!)」だよ"])
    }

    /// 名前がはっきりしていて、小さい字やのばす音がない絵
    private static let clearWords = words.filter { w in
        !["ひげ", "いえ", "くつ", "ぼうし"].contains(w.name) && w.name.allSatisfy { (try? split(String($0))) != nil }
    }

    private static func shiritori(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        guard (2...6).contains(letters.count) else { throw PuzzleError("答えは 2〜6文字にしてね") }
        let all = clearWords.filter { $0.name != letters.joined() }
        for _ in 0..<400 {
            var chain = [all[rng.next(all.count)]]
            while chain.count < letters.count {
                let next = all.filter { w in w.name.first == chain.last!.name.last && !chain.contains { $0.name == w.name } }
                guard !next.isEmpty else { break }
                chain.append(next[rng.next(next.count)])
            }
            guard chain.count == letters.count, readings(chain.map(\.name), letters) == [letters.joined()] else { continue }
            let order = rng.shuffled(Array(chain.indices))
            guard order != Array(chain.indices) else { continue }
            let per = order.count <= 5 ? 5 : 3
            let blocks = stride(from: 0, to: order.count, by: per).map { s in
                let part = order[s..<min(s + per, order.count)]
                return PuzzleBlock(rows: [part.map { PuzzleCell(chain[$0].emoji) }, part.map { PuzzleCell(letters[$0]) }], style: .plain)
            }
            return (blocks, "絵ふだを つなげて、1れつに ならべなおせ。",
                    ["絵の名前で、ある あそびが できるよ", "しりとりの順に ならべて、下の文字を 読もう。さいしょは \(chain[0].name)"])
        }
        throw PuzzleError("うまく ならびませんでした。「別の紙にする」を おしてね")
    }

    /// しりとりで全部つなぐ並べ方から読める答えを、全部さがす
    static func readings(_ names: [String], _ letters: [String]) -> Set<String> {
        var out: Set<String> = []
        func go(_ path: [Int]) {
            if path.count == names.count { out.insert(path.map { letters[$0] }.joined()); return }
            for i in names.indices where !path.contains(i) && (path.isEmpty || names[path.last!].last == names[i].first) { go(path + [i]) }
        }
        go([])
        return out
    }

    private static func leftover(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        guard (2...5).contains(letters.count) else { throw PuzzleError("答えは 2〜5文字にしてね") }
        let picks = Array(rng.shuffled(clearWords.filter { $0.name.count == letters.count && $0.name != letters.joined() }).prefix(3))
        let lines = picks.map { $0.name.map(String.init) } + [letters]
        let cols = letters.indices.map { c in rng.shuffled(lines.map { $0[c] }) }
        let rows = lines.indices.map { r in cols.map { PuzzleCell($0[r]) } }
        return ([PuzzleBlock(rows: rows, style: .table), PuzzleBlock(text: (picks.map(\.emoji) + ["？"]).joined(separator: "　"))],
                "左から右へ、1れつから 1文字ずつ。どの文字も つかうのは 1回だけ。",
                ["まずは「\(picks[0].name)」を さがして けそう", "絵の名前を ぜんぶ けすと、\(letters.count)文字 のこるよ"])
    }

    /// 「け」→「2→」。あ段は ●
    static func flick(_ letter: String) throws(PuzzleError) -> String {
        let (base, mark) = try split(letter)
        if base == "を" { return "0←" }
        if base == "ん" { return "0↑" }
        let col = table.firstIndex { $0.contains(base) }!
        let row = Array(table[col]).firstIndex(of: Character(base))!
        return "\((col + 1) % 10)\(["●", "←", "↑", "→", "↓"][row])\(mark)"
    }

    /// ローマ字。よみ方が 1 つに決まらないものは使わない
    static func romaji(_ letters: [String]) throws(PuzzleError) -> String {
        var out = ""
        for (i, l) in letters.enumerated() {
            let (base, mark) = try split(l)
            if base == "ん" {
                if i + 1 < letters.count, "あいうえおやゆよ".contains(letters[i + 1]) {
                    throw PuzzleError("「ん\(letters[i + 1])」は、ローマ字だと よみ方が 2つに なってしまいます。ほかの紙を えらんでね")
                }
                out += "N"
                continue
            }
            if let special = ["し": "SHI", "ち": "CHI", "つ": "TSU", "ふ": "FU", "じ": "JI"][l] { out += special; continue }
            let col = table.firstIndex { $0.contains(base) }!
            let vowel = ["A", "I", "U", "E", "O"][base == "を" ? 4 : Array(table[col]).firstIndex(of: Character(base))!]
            let plain = ["", "K", "S", "T", "N", "H", "M", "Y", "R", "W"][col]
            guard let sound = mark.isEmpty ? plain : mark == "゜" ? (plain == "H" ? "P" : nil) : ["K": "G", "S": "Z", "T": "D", "H": "B"][plain],
                  !["ぢ", "づ"].contains(l) else {
                throw PuzzleError("「\(l)」は、この紙では使えません。ほかの紙を えらんでね")
            }
            out += sound + vowel
        }
        return out
    }

    private static func fraction(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        func code(_ s: String) -> String { s.unicodeScalars.map { "\($0.value - 64)/26" }.joined(separator: "　") }
        let answer = try romaji(letters)
        var rows: [PuzzleBlock] = []
        var first = ""
        for w in rng.shuffled(clearWords.filter { $0.name.count == 2 && $0.name != letters.joined() }) where rows.count < 2 {
            guard let r = try? romaji(w.name.map(String.init)), r.count <= 4 else { continue }
            if rows.isEmpty { first = "\(w.emoji) ＝ \(w.name) ＝ \(r)" }
            rows.append(PuzzleBlock(text: "\(w.emoji) ＝ \(code(r))"))
        }
        return (rows + [PuzzleBlock(text: "？ ＝ \(code(answer))")], "26こで ひとそろいの、文字が ある。",
                ["26文字 あるものと いえば、アルファベット。1番目は A、2番目は B", "ローマ字で 読もう。\(first)"])
    }

    /// その文字がいる行（が行・ぱ行も）
    static func row(of letter: String) throws(PuzzleError) -> [String] {
        let (base, mark) = try split(letter)
        if "わをん".contains(base) { return ["わ", "を", "ん"] }
        let plain = table.first { $0.contains(base) }!.filter { $0 != " " }.map(String.init)
        guard !mark.isEmpty else { return plain }
        let voiced = plain.map { ($0 + (mark == "゛" ? "\u{3099}" : "\u{309A}")).precomposedStringWithCanonicalMapping }
        guard voiced.allSatisfy({ $0.unicodeScalars.count == 1 }) else { throw PuzzleError("「\(letter)」は、この紙では使えません。ほかの紙を えらんでね") }
        return voiced
    }

    private static func missing(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        var rows: [[PuzzleCell]] = []
        for l in letters {
            let cells = rng.shuffled(try row(of: l).filter { $0 != l }).map { PuzzleCell($0, edges: "b") }
            rows.append(cells + [PuzzleCell](repeating: PuzzleCell(), count: 4 - cells.count))
        }
        return ([PuzzleBlock(rows: rows, style: .tiles)], "どの だんにも、1文字ずつ いない だれかが いる。",
                ["五十音の「行」を 思い出そう。か行なら、か・き・く・け・こ", "1だん目に いないのは「\(letters[0])」。上から順に 読もう"])
    }

    /// ほんとうが 1 つだけになるのは、答えの箱に宝があるときだけ
    private static func chests(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        let answer = letters.joined()
        guard letters.count <= 6 else { throw PuzzleError("答えは 6文字までにしてね") }
        let names = rng.shuffled([answer] + rng.shuffled(clearWords.map(\.name).filter { $0.count <= 4 && $0 != answer }).prefix(2))
        while true {
            // 箱ごとに、どの箱のことを・ある／ない のどちらで言うか
            let says = names.indices.map { _ in (about: rng.next(3), yes: rng.next(2) == 0) }
            let fits = names.indices.filter { t in says.filter { ($0.about == t) == $0.yes }.count == 1 }
            guard fits.map({ names[$0] }) == [answer], Set(says.map(\.about)).count > 1, Set(says.map(\.yes)).count == 2 else { continue }
            let rows = names.indices.map { i in
                let who = says[i].about == i ? "この箱" : "「\(names[says[i].about])」"
                return [PuzzleCell(names[i]), PuzzleCell("宝は \(who)\(says[i].yes ? "の 中" : "には ない")")]
            }
            return ([PuzzleBlock(rows: rows, style: .plain)], "ほんとうの ことが 書いてある 箱は、1つだけ。宝は どの 箱？",
                    ["宝が「\(names.first { $0 != answer }!)」に あるとしたら、ほんとうの箱は いくつ？", "3つの箱 それぞれに、宝があるとして ためそう。ほんとうが 1つに なるのは？"])
        }
    }

    // MARK: - 数字の答え

    private static func dice(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        let digits = letters.compactMap { Int($0) }
        guard digits.count <= 5, digits.allSatisfy({ (1...6).contains($0) }) else { throw PuzzleError("答えは、1〜6 だけを使った 5けたまでの 数字にしてね") }
        func face(_ n: Int) -> String { String(UnicodeScalar(UInt32(0x2680 + n - 1))!) }
        // 聞く目は、できるだけ例に出さない
        let asked = digits.map { 7 - $0 }
        let mixed = rng.shuffled(Array(1...6))
        let shown = (mixed.filter { !asked.contains($0) } + mixed.filter { asked.contains($0) }).prefix(3).sorted()
        return ([PuzzleBlock(rows: shown.map { [PuzzleCell(face($0)), PuzzleCell("→"), PuzzleCell("\(7 - $0)")] }, style: .plain),
                 PuzzleBlock(rows: [(asked.map(face) + ["→", "？"]).map { PuzzleCell($0) }], style: .plain)],
                "サイコロの ひみつを 知っているか？", ["見えない所にも 数字が あるよ", "サイコロの うらがわの数。たすと 7になる"])
    }

    private static func number(_ letters: [String], _ range: ClosedRange<Int>) throws(PuzzleError) -> Int {
        guard let n = Int(letters.joined()), range.contains(n), letters.first != "0" else {
            throw PuzzleError("答えは \(range.lowerBound)〜\(range.upperBound) の 数字にしてね")
        }
        return n
    }

    private static func clock(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        let n = try number(letters, 1...12)
        /// 12 をこえて ひと回りするたし算
        func wrap(_ n: Int) -> (Int, Int) { let a = n + rng.next(13 - n); return (a, n + 12 - a) }
        let others = rng.shuffled((1...11).filter { $0 != n })
        let sum = rng.shuffled((5...11).filter { $0 != n && !others.prefix(2).contains($0) })[0]
        let a = 1 + rng.next(sum - 1)
        let rows = [((a, sum - a), sum)] + others.prefix(2).map { (wrap($0), $0) }
        let ask = wrap(n)
        return (rows.map { PuzzleBlock(text: "\($0.0.0) ＋ \($0.0.1) → \($0.1)") } + [PuzzleBlock(text: "\(ask.0) ＋ \(ask.1) → ？")],
                "この たし算は、まちがっていない。", ["12より 大きい数が 出てこないのは なぜ？", "\(ask.0)時の \(ask.1)時間後は、なん時？"])
    }

    static let zodiacAnimals = ["🐭", "🐮", "🐯", "🐰", "🐲", "🐍", "🐴", "🐑", "🐵", "🐔", "🐶", "🐗"]

    private static func zodiac(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        let n = try number(letters, 5...23)
        // 例に出す 1〜3 だけでは解けない組にする
        let pairs = (4...12).filter { (1...12).contains(n - $0) && n - $0 != $0 }
        let a = pairs[rng.next(pairs.count)]
        let ask = rng.shuffled([a, n - a]).map { zodiacAnimals[$0 - 1] }.joined(separator: " ＋ ")
        return ((1...3).map { PuzzleBlock(text: "\(zodiacAnimals[$0 - 1]) → \($0)") } + [PuzzleBlock(text: "\(ask) → ？")],
                "動物たちが、年の順に ならんでいる。",
                ["お正月に 主役になる 動物たち", "ね・うし・とら・う・たつ・み・うま・ひつじ・さる・とり・いぬ・い と 数えよう"])
    }

    /// 画数。書体で変わりやすい き・さ・そ・ふ・ゆ・り は使わない
    static let strokeCount: [String: Int] = {
        var out: [String: Int] = [:]
        for (n, s) in [(1, "くしつてのひへるろん"), (2, "いうえこすちとぬねみめよられわ"), (3, "あおかけせにはまもやむを"), (4, "たなほ")] {
            for c in s { out[String(c)] = n }
        }
        return out
    }()

    static func strokes(of word: String) -> Int? {
        var n = 0
        for c in word { guard let s = strokeCount[String(c)] else { return nil }; n += s }
        return n
    }

    private static func strokes(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        let n = try number(letters, 3...16)
        let all = clearWords.compactMap { w in strokes(of: w.name).map { (name: w.name, count: $0) } }
        var asks = all.filter { $0.count == n }.map(\.name)
        if asks.count < 3 {
            for a in all { for b in all where a.name < b.name && a.count + b.count == n { asks.append("\(a.name) ＋ \(b.name)") } }
        }
        guard !asks.isEmpty else { throw PuzzleError("この数字では 作れません。ほかの数字にしてね") }
        let ask = asks[rng.next(asks.count)]
        let shown = (1...3).map { k in rng.shuffled(strokeCount.filter { $0.value == k && !ask.contains($0.key) }.keys.sorted())[0] }
        let rows = shown.map { ($0, strokeCount[$0]!) } + [(shown[1] + shown[0], 3)]
        return (rows.map { PuzzleBlock(text: "\($0.0) → \($0.1)") } + [PuzzleBlock(text: "\(ask) → ？")],
                "ふでが 紙に おりた あとを 数えろ。", ["文字を ゆっくり 書いてみよう", "ひらがなの 画数を たした数だよ"])
    }

    /// ◎（数字も場所も）と ○（数字だけ）の数
    static func judge(_ guess: [Int], _ code: [Int]) -> [Int] {
        let hit = zip(guess, code).filter { $0 == $1 }.count
        return [hit, guess.filter { code.contains($0) }.count - hit]
    }

    private static func safe(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        let code = letters.compactMap { Int($0) }
        guard code.count == 3, Set(code).count == 3 else { throw PuzzleError("答えは、ちがう数字を 3つ ならべてね（例：725）") }
        let all = (0..<1000).map { [$0 / 100, $0 / 10 % 10, $0 % 10] }.filter { Set($0).count == 3 }
        func only(_ gs: [[Int]]) -> Bool { all.filter { c in gs.allSatisfy { judge($0, c) == judge($0, code) } }.count == 1 }
        let usable = all.filter { (1...2).contains(judge($0, code).reduce(0, +)) }
        var best: [[Int]] = []
        for _ in 0..<12 where best.isEmpty || best.count > 5 {
            var left = all, gs: [[Int]] = []
            while left.count > 1 {
                let g = usable[rng.next(usable.count)]
                let next = left.filter { judge(g, $0) == judge(g, code) }
                if next.count < left.count { gs.append(g); left = next }
            }
            // なくても答えが決まる手がかりは、はずす
            for g in gs where only(gs.filter { $0 != g }) { gs.removeAll { $0 == g } }
            if best.isEmpty || gs.count < best.count { best = gs }
        }
        let rows = best.map { g in
            let j = judge(g, code)
            return [PuzzleCell(g.map(String.init).joined()), PuzzleCell(String(repeating: "◎", count: j[0]) + String(repeating: "○", count: j[1]))]
        }
        return ([PuzzleBlock(rows: rows, style: .plain)],
                "◎は 数字も 場所も 正しい。○は 数字だけ 正しくて、場所が ちがう。印の数だけ 正しい数字が ある。おなじ数字は 2回 出てこない。",
                ["◎や ○の 数が ちがう 2つを くらべて、どの数字が 正しいか 考えよう", "はじめの数字は \(code[0])。のこりの 2つを さがそう"])
    }
}

extension Puzzle {
    /// 正解が変わったときに、同じしくみで その答えの紙を作り直す。
    /// 一覧の手書きの謎（rule で描いた紙）も、同じしくみの種類で作り直す。
    /// 作れないときは、そのわけ（画面にそのまま出せる）を投げる
    public func remade(answer: String) throws(PuzzleError) -> PuzzleDraft {
        var r = recipe
        if r.kind == .rule {
            guard let card = PuzzleLibrary.cards.first(where: { $0.draft.puzzle.recipe == recipe }) else {
                throw PuzzleError("ひらめき謎（ルール探し）は、答えに合わせて作り直せません。「この紙を直す」で例を書きかえてね")
            }
            guard let mine = card.remake(current: answer), Answers.isCorrect(mine.answer, answers: [answer]) else {
                throw PuzzleError("この紙は、答えと図が組になっているので、ほかの答えでは作れません。「ほかの紙に かえる」で えらび直してね")
            }
            r = mine
        } else {
            r.answer = answer
            // なぞなぞの文は前の答えのものなので外す
            r.ask = nil
        }
        return try PuzzleMaker.make(r)
    }
}

extension PuzzleKind {
    /// 答えを入れるだけで、アプリが紙を作れる種類か。
    /// 漢字の謎・手紙・きえた文字（使える文字が少ない）・ひらめき謎は、作る人が自分で考えて書く所がある
    public var followsAnswer: Bool {
        switch self {
        case .jukugo, .kanjiSum, .kanjiSplit, .letter, .sequences, .rule: false
        default: true
        }
    }
}

extension PuzzleCard {
    /// 答えを変えるだけで、同じしくみの紙をアプリが作れるか（答えと図が組になっている謎・漢字の謎などは false）
    public var followsAnswer: Bool {
        guard let r = remake(current: draft.answer) else { return false }
        return r.kind.followsAnswer
    }
}
