import Foundation
import Testing
@testable import NazoCore

@Suite("暗号の紙")
struct PuzzleTests {
    static let answers = ["かさ", "たまご", "そら", "ほうせき", "けむり", "せんぷうき", "いけ", "だいや"]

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
        case .rule:
            return nil
        }
    }

    @Test("どの種類も、紙だけを見て解くと答えになる", arguments: PuzzleKind.allCases.filter { $0 != .rule && $0 != .sudoku })
    func solvable(kind: PuzzleKind) throws {
        for a in Self.answers {
            for seed in 0..<40 {
                let d = try PuzzleMaker.make(PuzzleRecipe(kind, answer: a, seed: seed))
                #expect(Self.solve(d.puzzle) == a, "\(kind) \(a) \(seed)")
                #expect(!d.text.isEmpty && d.hints.count == 2)
            }
        }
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
            let a = try PuzzleMaker.make(PuzzleRecipe(kind, answer: "かさ", seed: 1))
            #expect(try PuzzleMaker.make(a.puzzle.recipe) == a)
            #expect((2..<6).contains { (try? PuzzleMaker.make(PuzzleRecipe(kind, answer: "かさ", seed: $0)))?.puzzle.blocks != a.puzzle.blocks })
            #expect(try JSONDecoder().decode(Puzzle.self, from: JSONEncoder().encode(a.puzzle)) == a.puzzle)
        }
    }

    @Test("作れない答えは、落ちずに理由を返す", arguments: [
        PuzzleRecipe(.maze, answer: ""), PuzzleRecipe(.maze, answer: "宝"), PuzzleRecipe(.maze, answer: "あいうえおかきくけ"),
        PuzzleRecipe(.shift, answer: "きって"), PuzzleRecipe(.address, answer: "けーき"), PuzzleRecipe(.arrows, answer: "き"),
        PuzzleRecipe(.tanuki, answer: "たけ"), PuzzleRecipe(.pictures, answer: "ほんを"), PuzzleRecipe(.sudoku, answer: "15", size: 4),
        PuzzleRecipe(.sudoku, answer: "ほうせきばこ", size: 4), PuzzleRecipe(.sudoku, answer: "12", size: 5), PuzzleRecipe(.maze, answer: "かさ", size: 2),
        PuzzleRecipe(.rule, answer: "あ", examples: [PuzzleExample("a", "b")], ask: "c"),
        PuzzleRecipe(.rule, answer: "あ", examples: [PuzzleExample("a", "b"), PuzzleExample("c", "d")]),
    ])
    func refuses(recipe: PuzzleRecipe) {
        #expect(throws: PuzzleError.self) { try PuzzleMaker.make(recipe) }
    }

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
            #expect(!c.draft.text.isEmpty && !c.draft.hints.isEmpty && !c.draft.puzzle.blocks.isEmpty)
            if c.draft.puzzle.recipe.kind != .rule { #expect(Self.solve(c.draft.puzzle) == c.draft.answer, "\(c.title)") }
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
