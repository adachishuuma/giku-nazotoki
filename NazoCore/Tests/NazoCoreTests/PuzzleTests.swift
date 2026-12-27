import Foundation
import Testing
@testable import NazoCore

@Suite("暗号の紙")
struct PuzzleTests {
    static let answers = ["かさ", "たまご", "そら", "ほうせき", "けむり", "せんぷうき", "いけ", "だいや"]

    static let numbers: [PuzzleKind: [String]] = [
        .dice: ["1", "41", "66", "12345"], .clock: (1...12).map { String($0) }, .zodiac: (5...23).map { String($0) },
        .strokes: (3...16).map { String($0) }, .safe: ["725", "012", "908"],
    ]

    static func name(_ emoji: String) -> String { PuzzleMaker.words.first { $0.emoji == emoji }!.name }

    /// 遊ぶ人の手順で紙を解く（作るコードとは別の道すじで確かめる）
    static func solve(_ p: Puzzle) -> String? {
        let b = p.blocks
        switch p.recipe.kind {
        case .pictures:
            return b[0].rows!.map { row in
                let name = Array(PuzzleMaker.words.first { $0.emoji == row[0].text }!.name)
                #expect(row.dropFirst().filter { $0.edges != nil }.count == name.count)
                return String(name[row.dropFirst().firstIndex { $0.tint == true }! - 1])
            }.joined()
        case .shift, .address:
            // 例だけからルールを導く
            let code = b[2].rows!.flatMap { $0 }.map { $0.text! }
            let ex = b[0].rows!.flatMap { row in
                zip(PuzzleMaker.words.first { $0.emoji == row[0].text }!.name.map(String.init), row.dropFirst(2).compactMap(\.text))
            }
            if p.recipe.kind == .address {
                for (l, c) in ex { #expect((try? PuzzleMaker.address(l)) == c) }
                return code.map { c in
                    let n = c.prefix { $0 != "゛" && $0 != "゜" }.split(separator: "-").map { Int($0)! }
                    let base = String(Array(PuzzleMaker.table[n[0] - 1])[n[1] - 1])
                    return c.hasSuffix("゛") ? (base + "\u{3099}").precomposedStringWithCanonicalMapping : c.hasSuffix("゜") ? (base + "\u{309A}").precomposedStringWithCanonicalMapping : base
                }.joined()
            }
            let o = PuzzleMaker.order
            let steps = Set(ex.map { (o.firstIndex(of: $1)! - o.firstIndex(of: $0)! + o.count) % o.count })
            #expect(steps.count == 1)
            return code.map { c in
                let u = c.decomposedStringWithCanonicalMapping.unicodeScalars.map { String($0) }
                let base = o[(o.firstIndex(of: u[0])! - steps.first! + o.count) % o.count]
                let mark = u.count < 2 ? "" : ["゛", "\u{3099}"].contains(u[1]) ? "\u{3099}" : "\u{309A}"
                return (base + mark).precomposedStringWithCanonicalMapping
            }.joined()
        case .rooms:
            let map = b.dropLast(2).flatMap { $0.rows!.flatMap { $0 } }
            #expect(Set(map.map { "\($0.edges ?? "")\($0.mark ?? "")" }).count == map.count)
            return b.last!.rows!.flatMap { $0 }.map { c in map.first { $0.edges == c.edges && $0.mark == c.mark }!.text! }.joined()
        case .arrows:
            let cells = b[0].rows!
            var r = cells.firstIndex { $0.contains { $0.mark != nil } }!
            var c = cells[r].firstIndex { $0.mark != nil }!
            var s = cells[r][c].text!
            for m in b[1].text!.split(separator: " ").dropFirst() {
                switch m { case "↑": r -= 1; case "↓": r += 1; case "→": c += 1; default: c -= 1 }
                s += cells[r][c].text!
            }
            return s
        case .maze:
            let g = b[0].rows!, n = g.count
            // 全部の道を調べる。着く道が 1 本だけのはず
            var found: [String] = []
            func go(_ r: Int, _ c: Int, _ from: String, _ s: String) {
                let t = g[r][c].text ?? ""
                if t == "🏁" { found.append(s); return }
                let next = t == "▶" ? s : s + t
                for (e, back, dr, dc) in [("t", "b", -1, 0), ("b", "t", 1, 0), ("l", "r", 0, -1), ("r", "l", 0, 1)] where e != from && !g[r][c].edges!.contains(e) {
                    #expect(!g[r + dr][c + dc].edges!.contains(back))
                    go(r + dr, c + dc, back, next)
                }
            }
            #expect(g.allSatisfy { $0.count == n })
            go(0, 0, "", "")
            #expect(found.count == 1)
            return found.first
        case .tanuki:
            let extra = b[1].text!.contains("たぬき") ? "た" : "け"
            return b[0].rows!.flatMap { $0 }.compactMap(\.text).filter { $0 != extra }.joined()
        case .sudoku:
            let cells = b[0].rows!.flatMap { $0 }, n = b[0].input!
            var rng = PuzzleRandom(99)
            let all = Sudoku.solve(cells.map { $0.text.flatMap { Int($0) } ?? 0 }, size: n, limit: 2, &rng)
            #expect(all.count == 1)
            let digits = Sudoku.marks.compactMap { m in cells.firstIndex { $0.mark == m } }.map { i in
                #expect(cells[i].text == nil)
                return all[0][i]
            }
            return digits.map { d in b.count > 1 ? b[1].rows![1][d - 1].text! : String(d) }.joined()
        case .spiral:
            // 右・下・左・上 と、ぶつかったら曲がりながら読む
            let g = b[0].rows!.map { $0.map { $0.text! } }, n = g.count
            var seen: Set<[Int]> = [], (r, c, d) = (0, 0, 0), s = ""
            while true {
                seen.insert([r, c]); s += g[r][c]
                var moved = false
                for _ in 0..<2 where !moved {
                    let (dr, dc) = [(0, 1), (1, 0), (0, -1), (-1, 0)][d]
                    if (0..<n).contains(r + dr), (0..<n).contains(c + dc), !seen.contains([r + dr, c + dc]) { r += dr; c += dc; moved = true } else { d = (d + 1) % 4 }
                }
                if !moved { break }
            }
            #expect(seen.count == n * n && s.hasPrefix("こたえは"))
            return String(s.dropFirst(4).filter { $0 != "★" })
        case .numbers:
            var map: [Character: Character] = [:]
            for row in b[0].rows! {
                let code = row.dropFirst(2).compactMap(\.text)
                let name = Self.name(row[0].text!)
                #expect(code.count == name.count)
                for (k, l) in zip(code, name) { #expect(map[Character(k)] == nil || map[Character(k)] == l); map[Character(k)] = l }
            }
            #expect(Set(map.values).count == map.count)
            return String(b[1].text!.prefix { $0 != " " }.map { map[$0]! })
        case .shiritori:
            let pics = b.flatMap { $0.rows![0] }.map { Self.name($0.text!) }, below = b.flatMap { $0.rows![1] }.map { $0.text! }
            var found: Set<String> = []
            func go(_ left: Set<Int>, _ last: Character?, _ s: String) {
                if left.isEmpty { found.insert(s) }
                for i in left where last == nil || pics[i].first == last { go(left.subtracting([i]), pics[i].last, s + below[i]) }
            }
            go(Set(pics.indices), nil, "")
            #expect(found.count == 1)
            return found.first
        case .leftover:
            var cols = b[0].rows![0].indices.map { c in b[0].rows!.map { $0[c].text! } }
            for e in b[1].text!.split(separator: "　").dropLast() {
                for (c, l) in Self.name(String(e)).enumerated() { cols[c].remove(at: cols[c].firstIndex(of: String(l))!) }
            }
            #expect(cols.allSatisfy { $0.count == 1 })
            return cols.map { $0[0] }.joined()
        case .flick:
            let keys: [Character: String] = ["1": "あいうえお", "2": "かきくけこ", "3": "さしすせそ", "4": "たちつてと", "5": "なにぬねの",
                                             "6": "はひふへほ", "7": "まみむめも", "8": "や（ゆ）よ", "9": "らりるれろ", "0": "わをんー　"]
            func read(_ c: String) -> String {
                let a = Array(c), l = String(Array(keys[a[0]]!)[Array("●←↑→↓").firstIndex(of: a[1])!])
                return a.count < 3 ? l : (l + (a[2] == "゛" ? "\u{3099}" : "\u{309A}")).precomposedStringWithCanonicalMapping
            }
            for row in b[0].rows! { #expect(row.dropFirst(2).compactMap(\.text).map(read).joined() == Self.name(row[0].text!)) }
            return b[2].rows!.flatMap { $0 }.map { read($0.text!) }.joined()
        case .fraction:
            func read(_ t: String) -> String {
                let abc = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
                let s = String(t.components(separatedBy: " ＝ ")[1].split(separator: "　").map { abc[Int($0.split(separator: "/")[0])! - 1] })
                return s.applyingTransform(.latinToHiragana, reverse: false)!
            }
            for x in b.dropLast() { #expect(read(x.text!) == Self.name(x.text!.components(separatedBy: " ＝ ")[0])) }
            return read(b.last!.text!)
        case .missing:
            let lines = ["あいうえお", "かきくけこ", "がぎぐげご", "さしすせそ", "ざじずぜぞ", "たちつてと", "だぢづでど", "なにぬねの", "はひふへほ",
                         "ばびぶべぼ", "ぱぴぷぺぽ", "まみむめも", "やゆよ", "らりるれろ", "わをん"]
            return b[0].rows!.map { row in
                let have = row.compactMap(\.text)
                let line = lines.first { $0.contains(have[0]) }!
                let gone = line.filter { !have.contains(String($0)) }
                #expect(gone.count == 1)
                return gone
            }.joined()
        case .chests:
            let boxes = b[0].rows!.map { ($0[0].text!, $0[1].text!) }
            let ok = boxes.map(\.0).filter { t in
                boxes.filter { name, says in
                    let about = says.contains("この箱") ? name : says.components(separatedBy: "「")[1].components(separatedBy: "」")[0]
                    return (about == t) != says.hasSuffix("ない")
                }.count == 1
            }
            #expect(ok.count == 1)
            return ok.first
        case .sequences:
            let full = ["🪐": "すきちかもどてか", "📅": "げかすもきどに", "🌈": "あだきみああむ", "🐭": "ねうとうたみうひさといい", "🔢": "いにさしごろしはきじ", "🍁": "はなあふ", "🎵": "どれみふぁそらしど", "1日": "つふみよいむなよこと"]
            var map: [Character: Character] = [:]
            for row in b[0].rows! {
                let text = Array(row[1].text!)
                let line = full[row[0].text!]!
                for (l, t) in zip(line, text) where l != t { #expect(map[t] == nil); map[t] = l }
            }
            return String(b[1].text!.prefix { $0 != " " }.map { map[$0]! })
        case .letter:
            let swap: (Character, Character) = ["✉️": ("て", "み"), "👓": ("め", "ね"), "🪞": ("か", "み"), "😊": ("え", "お"), "9月": ("く", "つ"), "東": ("ひ", "し")][b[0].text!]!
            let plain = String(b[1].text!.map { $0 == swap.0 ? swap.1 : $0 })
            return plain == "みなみの ぎゃくは、どっち？" ? "きた" : plain.replacingOccurrences(of: "あんごうは ", with: "")
        case .kanjiSplit:
            return b.last!.text!.components(separatedBy: " → ")[0].split(separator: " ").map { k in PuzzleMaker.splits.first { $0.kanji == k }!.kana }.joined()
        case .kanjiSum:
            // 部品までばらして数える
            func parts(_ f: String) -> [Character: Int] {
                var out: [Character: Int] = [:], sign = 1
                for c in f where c != " " {
                    if c == "＋" || c == "－" { sign = c == "＋" ? 1 : -1; continue }
                    let sub = PuzzleMaker.sums.first { $0.kanji == String(c) && $0.formula.contains("＋") }.map { parts($0.formula) } ?? [c: 1]
                    for (k, v) in sub { out[k, default: 0] += v * sign }
                }
                return out.filter { $0.value != 0 }
            }
            // 引き算の字（好・鳴・明）は、2 回出て打ち消し合うものだけ
            let extra: [Character: String] = ["好": "女＋子", "鳴": "口＋鳥", "明": "日＋月"]
            func open(_ f: String) -> [Character: Int] {
                var p = parts(f)
                for (k, v) in extra { if let n = p.removeValue(forKey: k) { for (c, m) in parts(v) { p[c, default: 0] += n * m } } }
                return p.filter { $0.value != 0 }
            }
            for x in b.dropLast() {
                let t = x.text!.components(separatedBy: " → ")
                #expect(open(t[0]) == open(PuzzleMaker.sums.first { $0.name == t[1] }!.kanji))
            }
            let ask = open(b.last!.text!.components(separatedBy: " → ")[0])
            return PuzzleMaker.sums.first { open($0.kanji) == ask }?.name
        case .jukugo:
            // どの熟語にも合う漢字は 1 つだけのはず
            let centers = b.dropLast().map { block -> String in
                let g = block.rows!, mid = g.firstIndex { $0.count == 5 && $0.contains { "①②③④".contains($0.text ?? "　") } }!
                let before = [mid > 0 ? g[0][2].text : nil, g[mid][0].text].compactMap { $0 }
                let after = [g[mid][4].text, mid + 1 < g.count ? g.last![2].text : nil].compactMap { $0 }
                let ok = PuzzleMaker.jukugo.filter { _, v in before.allSatisfy { v.before.contains($0) } && after.allSatisfy { v.after.contains($0) } }
                #expect(ok.count == 1, "\(before) \(after)")
                return ok.first!.key
            }.joined()
            return PuzzleMaker.kanjiOf.first { $0.value == centers }?.key
        case .dice:
            let back = ["⚀": "6", "⚁": "5", "⚂": "4", "⚃": "3", "⚄": "2", "⚅": "1"]
            for r in b[0].rows! { #expect(back[r[0].text!] == r[2].text) }
            return b[1].rows![0].dropLast(2).map { back[$0.text!]! }.joined()
        case .clock:
            func sum(_ t: String) -> Int { (t.components(separatedBy: " → ")[0].components(separatedBy: " ＋ ").map { Int($0)! }.reduce(0, +) - 1) % 12 + 1 }
            for x in b.dropLast() { #expect(String(sum(x.text!)) == x.text!.components(separatedBy: " → ")[1]) }
            return String(sum(b.last!.text!))
        case .zodiac:
            let ask = b.last!.text!.components(separatedBy: " → ")[0].components(separatedBy: " ＋ ")
            #expect(Set(ask).count == 2)
            return String(ask.map { PuzzleMaker.zodiacAnimals.firstIndex(of: $0)! + 1 }.reduce(0, +))
        case .strokes:
            func count(_ t: String) -> Int { t.components(separatedBy: " → ")[0].filter { !" ＋".contains($0) }.map { PuzzleMaker.strokeCount[String($0)]! }.reduce(0, +) }
            for x in b.dropLast() { #expect(String(count(x.text!)) == x.text!.components(separatedBy: " → ")[1]) }
            return String(count(b.last!.text!))
        case .safe:
            let clues = b[0].rows!.map { (Array($0[0].text!), $0[1].text!) }
            #expect(clues.count <= 6)
            let ok = (0..<1000).map { Array(String(repeating: "0", count: 3 - String($0).count) + String($0)) }.filter { c in
                Set(c).count == 3 && clues.allSatisfy { g, marks in
                    let same = (0..<3).filter { g[$0] == c[$0] }.count
                    return marks.filter { $0 == "◎" }.count == same && marks.filter { $0 == "○" }.count == g.filter { c.contains($0) }.count - same
                }
            }
            #expect(ok.count == 1)
            return ok.first.map { String($0) }
        case .rule:
            return nil
        }
    }

    @Test("どの種類も、紙だけを見て解くと答えになる", arguments: PuzzleKind.allCases.filter { $0 != .rule && $0 != .sudoku && !$0.isNumeric && !$0.mayNeedInput && $0 != .sequences })
    func solvable(kind: PuzzleKind) throws {
        for a in Self.answers {
            for seed in 0..<40 {
                let d = try PuzzleMaker.make(PuzzleRecipe(kind, answer: a, seed: seed))
                #expect(Self.solve(d.puzzle) == a, "\(kind) \(a) \(seed)")
                #expect(!d.text.isEmpty && d.hints.count == 2)
            }
        }
    }

    @Test("数字の答えの紙も、紙だけを見て解くと答えになる", arguments: PuzzleKind.allCases.filter(\.isNumeric))
    func solvableNumbers(kind: PuzzleKind) throws {
        for a in Self.numbers[kind]! {
            for seed in 0..<20 {
                let d = try PuzzleMaker.make(PuzzleRecipe(kind, answer: a, seed: seed))
                #expect(Self.solve(d.puzzle) == a, "\(kind) \(a) \(seed)")
            }
        }
    }

    @Test("漢字の謎：アプリが知っている答えは、全部そのまま作れて解ける")
    func kanji() throws {
        let known: [(PuzzleKind, [String])] = [
            (.jukugo, PuzzleMaker.kanjiOf.keys.sorted()), (.kanjiSum, PuzzleMaker.sums.map(\.name)),
            (.sequences, PuzzleMaker.sequenceLetters + ["ちかみち", "たから", "そら", "つなひき", "ことし", "よふかし", "ごはなし", "ふふふ", "すきちかもて"]),
            (.kanjiSplit, ["はむ", "かに", "たに", "はむたろ", "はちみ"]), (.letter, ["みかん", "ねこ", "おに", "つき", "ほし"]),
        ]
        for (kind, answers) in known {
            for a in answers {
                for seed in 0..<5 {
                    #expect(Self.solve(try PuzzleMaker.make(PuzzleRecipe(kind, answer: a, seed: seed)).puzzle) == a, "\(kind) \(a) \(seed)")
                }
            }
        }
    }

    @Test("漢字の謎：アプリが知らない答えは、作る人が書いたもので作る")
    func kanjiByHand() throws {
        #expect(throws: PuzzleError.self) { try PuzzleMaker.make(PuzzleRecipe(.jukugo, answer: "さくら")) }
        var r = PuzzleRecipe(.jukugo, answer: "さくら", ask: "桜")
        #expect(throws: PuzzleError.self) { try PuzzleMaker.make(r) }
        r.examples = PuzzleMaker.compassExamples([.init(center: "桜", around: ["夜", "葉", "色", ""])])
        let rows = try PuzzleMaker.make(r).puzzle.blocks[0].rows!
        #expect(rows.map { $0.map { $0.text ?? "・" }.joined() } == ["・・夜・・", "・・↓・・", "葉→①→色"])
        let sum = try PuzzleMaker.make(PuzzleRecipe(.kanjiSum, answer: "うみ", ask: "毎+シ")).puzzle.blocks.last!.text
        #expect(sum == "毎 ＋ シ → ？")
        #expect(try PuzzleMaker.make(PuzzleRecipe(.kanjiSplit, answer: "いか", ask: "加")).puzzle.blocks.last!.text == "加 → ？")
        let d = try PuzzleMaker.make(PuzzleRecipe(.letter, answer: "さる", ask: "きに のぼる どうぶつ、おしりが あかい"))
        #expect(d.puzzle.blocks[1].text != "きに のぼる どうぶつ、おしりが あかい")
    }

    @Test("うずまきに、自分のなぞなぞを書ける")
    func spiralQuestion() throws {
        let d = try PuzzleMaker.make(PuzzleRecipe(.spiral, answer: "ひとで", ask: "うみに いる ほしは？"))
        #expect(d.puzzle.blocks[0].rows!.map { $0.map { $0.text! }.joined() } == ["うみに", "は？い", "しほる"])
    }

    @Test("数独は解き方が 1 つだけ", arguments: [(4, "314"), (4, "44"), (4, "かさ"), (6, "らんぷ"), (6, "ほうせき"), (9, "9999"), (9, "せんぷうき")])
    func sudoku(size: Int, answer: String) throws {
        for seed in 0..<(size == 9 ? 4 : 25) {
            let d = try PuzzleMaker.make(PuzzleRecipe(.sudoku, answer: answer, seed: seed, size: size))
            #expect(Self.solve(d.puzzle) == answer)
        }
    }

    @Test("数独の見せる数字を自分で選ぶ。へらしすぎると理由を返す")
    func ownSudoku() throws {
        var r = PuzzleRecipe(.sudoku, answer: "123", seed: 3, size: 4)
        let auto = try PuzzleMaker.make(r)
        r.open = Sudoku.openCells(of: auto.puzzle)
        #expect(try PuzzleMaker.make(r).puzzle.blocks == auto.puzzle.blocks)
        r.open = [0]
        #expect(throws: PuzzleError.self) { try PuzzleMaker.make(r) }
    }

    @Test("同じ作り方なら同じ紙、番号を変えると別の紙。保存しても変わらない")
    func stable() throws {
        for kind in PuzzleKind.allCases where kind != .rule {
            let answer = kind == .safe ? "725" : kind == .dice ? "4" : kind.isNumeric ? "8" : kind == .kanjiSplit ? "はむ" : kind.mayNeedInput ? "ほし" : "かさ"
            let a = try PuzzleMaker.make(PuzzleRecipe(kind, answer: answer, seed: 1))
            #expect(try PuzzleMaker.make(a.puzzle.recipe) == a)
            // うずまきと、「ほし」を手紙にしたもの（ひがし だけ）は、いつも同じ形
            #expect(kind == .spiral || kind == .letter || (2..<6).contains { (try? PuzzleMaker.make(PuzzleRecipe(kind, answer: answer, seed: $0)))?.puzzle.blocks != a.puzzle.blocks })
            #expect(try JSONDecoder().decode(Puzzle.self, from: JSONEncoder().encode(a.puzzle)) == a.puzzle)
        }
    }

    @Test("作れない答えは、落ちずに理由を返す", arguments: Self.refused)
    func refuses(recipe: PuzzleRecipe) {
        #expect(throws: PuzzleError.self) { try PuzzleMaker.make(recipe) }
    }

    static let refused: [PuzzleRecipe] = [
        PuzzleRecipe(.maze, answer: ""), PuzzleRecipe(.maze, answer: "宝"), PuzzleRecipe(.maze, answer: "あいうえおかきくけ"),
        PuzzleRecipe(.shift, answer: "きって"), PuzzleRecipe(.address, answer: "けーき"), PuzzleRecipe(.arrows, answer: "き"),
        PuzzleRecipe(.tanuki, answer: "たけ"), PuzzleRecipe(.pictures, answer: "ほんを"), PuzzleRecipe(.sudoku, answer: "15", size: 4),
        PuzzleRecipe(.sudoku, answer: "ほうせきばこ", size: 4), PuzzleRecipe(.sudoku, answer: "12", size: 5), PuzzleRecipe(.maze, answer: "かさ", size: 2),
        PuzzleRecipe(.dice, answer: "7"), PuzzleRecipe(.dice, answer: "かさ"), PuzzleRecipe(.clock, answer: "13"), PuzzleRecipe(.clock, answer: "0"),
        PuzzleRecipe(.zodiac, answer: "4"), PuzzleRecipe(.strokes, answer: "99"), PuzzleRecipe(.safe, answer: "77"), PuzzleRecipe(.safe, answer: "773"),
        PuzzleRecipe(.kanjiSum, answer: "さくら"), PuzzleRecipe(.kanjiSum, answer: "ほし", ask: "星"), PuzzleRecipe(.kanjiSplit, answer: "さくら"),
        PuzzleRecipe(.letter, answer: "さる"), PuzzleRecipe(.sequences, answer: "きって"), PuzzleRecipe(.sequences, answer: "ほうせき"), PuzzleRecipe(.jukugo, answer: "あ", ask: "花火山空水"),
        PuzzleRecipe(.leftover, answer: "あ"), PuzzleRecipe(.shiritori, answer: "あ"), PuzzleRecipe(.fraction, answer: "ほんや"),
        PuzzleRecipe(.missing, answer: "きって"), PuzzleRecipe(.flick, answer: "けーき"), PuzzleRecipe(.numbers, answer: "ほんを"),
        PuzzleRecipe(.spiral, answer: "あ", ask: String(repeating: "あ", count: 25)),
        PuzzleRecipe(.rule, answer: "あ", examples: [PuzzleExample("a", "b")], ask: "c"),
        PuzzleRecipe(.rule, answer: "あ", examples: [PuzzleExample("a", "b"), PuzzleExample("c", "d")]),
    ]

    @Test("ほとんどのひらがなに絵がある（ないのは を・づ・ぢ など）")
    func pictures() {
        let none = PuzzleMaker.order.filter { l in !PuzzleMaker.words.contains { $0.name.contains(l) } }
        #expect(none == ["を"])
        #expect(Set(PuzzleMaker.words.map(\.name)).count == PuzzleMaker.words.count)
        #expect(PuzzleMaker.words.allSatisfy { $0.name.count <= 7 && Answers.isHiragana($0.name) })
    }

    @Test("謎の一覧：答えは一覧に出す前に解いて確かめてある")
    func library() {
        #expect(Set(PuzzleLibrary.cards.map(\.id)).count == PuzzleLibrary.cards.count)
        for c in PuzzleLibrary.cards {
            #expect((1...5).contains(c.level))
            #expect(!c.draft.text.isEmpty && !c.draft.hints.isEmpty && !c.draft.puzzle.blocks.isEmpty)
            if c.draft.puzzle.recipe.kind != .rule { #expect(Self.solve(c.draft.puzzle) == c.draft.answer, "\(c.title)") }
        }
    }

    @Test("一覧の謎は、同じ仕組みのまま答えを変えられる")
    func remake() throws {
        let fixed = PuzzleLibrary.cards.filter { $0.remake(current: "") == nil }.map(\.id)
        #expect(fixed.isEmpty)
        for c in PuzzleLibrary.cards {
            guard let r = c.remake(current: "") else { continue }
            #expect(r.answer == c.draft.answer)
            #expect(Self.solve(try PuzzleMaker.make(r).puzzle) == c.draft.answer, "\(c.title)")
            // 今の正解で作れるなら、それがはじめから入る
            if r.kind.mayNeedInput { continue }
            let mine = r.kind.isNumeric ? (r.kind == .safe ? "382" : "5") : "たから"
            #expect(c.remake(current: mine)?.answer == mine, "\(c.title)")
        }
    }

    @Test("正解だけ直すと、紙とのずれを知らせる。紙のない古いデータも読める")
    func mismatch() throws {
        var c = TreasureHunt.small.course(id: "x")
        #expect(Validator.validate(c).issues.isEmpty)
        c.turns[0].questions[1].answers = ["かに"]
        #expect(Validator.validate(c).warnings.contains { $0.message.contains("暗号の紙") && $0.location == .question("q_2") })
        #expect(try JSONDecoder().decode(Prompt.self, from: Data(#"{"text":"a"}"#.utf8)).puzzle == nil)
    }
}
