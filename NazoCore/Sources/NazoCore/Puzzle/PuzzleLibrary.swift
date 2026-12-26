import Foundation

/// できあがっている謎。選ぶだけで使える（中身はすべて自作）。
public struct PuzzleCard: Equatable, Sendable, Identifiable {
    public enum Genre: String, CaseIterable, Sendable {
        case insight, cipher, logic

        public var label: String {
            switch self {
            case .insight: "ひらめき"
            case .cipher: "暗号"
            case .logic: "数独・迷路"
            }
        }
    }

    public var id: String
    public var title: String
    public var genre: Genre
    /// むずかしさ 1〜3
    public var level: Int
    public var draft: PuzzleDraft
}

public enum PuzzleLibrary {
    public static let cards: [PuzzleCard] = insight + cipher + logic

    private static func rule(_ id: String, _ title: String, _ level: Int, _ rows: [(String, String)], ask: String, answer: String,
                             text: String, hints: [String]) -> PuzzleCard {
        let recipe = PuzzleRecipe(.rule, answer: answer, examples: rows.map { PuzzleExample($0.0, $0.1) }, ask: ask)
        return made(id, title, .insight, level, recipe, text: text, hints: hints)
    }

    /// 中身は決まっているので、作れないことはない（テストで確かめる）
    private static func made(_ id: String, _ title: String, _ genre: PuzzleCard.Genre, _ level: Int, _ recipe: PuzzleRecipe,
                             text: String? = nil, hints: [String]? = nil) -> PuzzleCard {
        guard var d = try? PuzzleMaker.make(recipe) else { preconditionFailure("謎の一覧「\(title)」が作れない") }
        if let text { d.text = text }
        if let hints { d.hints = hints }
        return PuzzleCard(id: id, title: title, genre: genre, level: level, draft: d)
    }

    private static let insight: [PuzzleCard] = [
        rule("doremi", "歌う石板", 1, [("1", "ど"), ("2", "れ"), ("3 3", "👂")], ask: "5 6", answer: "そら",
             text: "石板から メロディーが 聞こえる…", hints: ["1から順に 歌ってみよう", "ど れ み ふぁ そ ら し に、1から番号をつけよう"]),
        rule("mirror", "かがみの国", 1, [("りす", "すり"), ("いか", "かい"), ("わに", "にわ")], ask: "いるか", answer: "かるい",
             text: "かがみの国では、ことばが すこし ちがう。", hints: ["右から 読んでみよう", "いるか を うしろから 読もう"]),
        rule("dots", "ほしくずの まほう", 1, [("ふた", "🐷"), ("こま", "ごま"), ("さる", "ざる")], ask: "たいや", answer: "だいや",
             text: "小さな ほしくずが 2つ、ことばに ふってきた。", hints: ["左と右で、かわった文字は どれ？", "1文字目に「゛」を つけよう"]),
        rule("weight", "ことばの おもさ", 2, [("🐱", "2"), ("🍎", "3"), ("🌻", "4")], ask: "🐰 ＋ 🐙", answer: "5",
             text: "絵には それぞれ おもさが ある。", hints: ["絵の名前を 声に出してみよう", "絵の名前の 文字の数だよ。うさぎ と たこ"]),
        rule("kanji", "石にきざまれた たし算", 2, [("木 ＋ 木", "はやし"), ("日 ＋ 生", "ほし"), ("田 ＋ 力", "おとこ")], ask: "山 ＋ 石", answer: "いわ",
             text: "むかしの人の、ふしぎな たし算。", hints: ["2つの漢字を くっつけてみよう", "山の下に 石を書くと…？"]),
        figure("dice", "海賊の サイコロ", 2, answer: "41",
             blocks: [PuzzleBlock(rows: [["⚀", "→", "6"], ["⚁", "→", "5"], ["⚃", "→", "3"]].map { $0.map { PuzzleCell($0) } }, style: .plain),
                      PuzzleBlock(rows: [["⚂", "⚅", "→", "？"].map { PuzzleCell($0) }], style: .plain)],
             text: "サイコロの ひみつを 知っているか？", hints: ["見えない所にも 数字が あるよ", "サイコロの うらがわの数。たすと 7になる"]),
        rule("zodiac", "動物たちの 行列", 3, [("🐭", "1"), ("🐮", "2"), ("🐯", "3")], ask: "🐵 ＋ 🐰", answer: "13",
             text: "動物たちが、年の順に ならんでいる。", hints: ["お正月に 主役になる 動物たち", "ね・うし・とら・う・たつ・み・うま・ひつじ・さる…と 数えよう"]),
        rule("strokes", "ふでの あと", 3, [("し", "1"), ("こ", "2"), ("さ", "3"), ("いし", "3")], ask: "つくえ", answer: "4",
             text: "ふでが 紙に おりた あとを 数えろ。", hints: ["文字を ゆっくり 書いてみよう", "ひらがなの 画数を たした数だよ"]),
        figure("spiral", "かたつむりの なぞ", 2, answer: "ひとで",
               blocks: [grid(["うみに", "は？い", "しほる"]), PuzzleBlock(text: "🐌")],
               text: "かたつむりのように、ぐるりと 読め。", hints: ["左上から、外がわを ぐるっと 回って まんなかへ", "「うみにいる ほしは？」手が 5本ある 生きものだよ"]),
        figure("acrostic", "航海日誌", 2, answer: "かがみ",
               blocks: ["かぜが ふく よる", "がけの うえに たち", "みなみの ほしを みた"].map { PuzzleBlock(text: $0) },
               text: "日誌の あたまに、だいじなものが かくれている。", hints: ["行の あたまを よく見よう", "1文字目を 上から 順に読もう"]),
        figure("week", "きえた 1日", 1, answer: "も",
               blocks: [grid(["げかす？きどに"])],
               text: "7つの 部屋の、1つだけ 名前が きえている。", hints: ["カレンダーを 見てみよう", "月・火・水…の 1文字目だよ"]),
    ]

    private static let cipher: [PuzzleCard] = [
        made("pictures", "色つきの ます", .cipher, 1, PuzzleRecipe(.pictures, answer: "つくえ", seed: 3)),
        made("tanuki", "あやしい 手紙", .cipher, 1, PuzzleRecipe(.tanuki, answer: "ひきだし", seed: 2)),
        made("arrows", "冒険の きろく", .cipher, 1, PuzzleRecipe(.arrows, answer: "ふなのり", seed: 5)),
        made("rooms", "文字の 部屋", .cipher, 2, PuzzleRecipe(.rooms, answer: "こうもり", seed: 4)),
        made("shift", "すりかえられた ことば", .cipher, 3, PuzzleRecipe(.shift, answer: "まくら", seed: 1)),
        made("address", "ことばの 住所", .cipher, 3, PuzzleRecipe(.address, answer: "ほんだな", seed: 6)),
    ]

    private static let logic: [PuzzleCard] = [
        made("maze", "うそつきの 迷路", .logic, 1, PuzzleRecipe(.maze, answer: "かいぞく", seed: 7, size: 6)),
        made("sudoku4", "ちいさな 数独", .logic, 1, PuzzleRecipe(.sudoku, answer: "314", seed: 8, size: 4)),
        made("sudoku6", "数独の とびら", .logic, 2, PuzzleRecipe(.sudoku, answer: "らんぷ", seed: 9, size: 6)),
        made("sudoku9", "海賊王の 数独", .logic, 3, PuzzleRecipe(.sudoku, answer: "おうかん", seed: 10, size: 9)),
    ]

    private static func grid(_ rows: [String]) -> PuzzleBlock {
        PuzzleBlock(rows: rows.map { $0.map { PuzzleCell(String($0)) } }, style: .table)
    }

    /// 図を手で書いた謎。作り方では作り直せないので、例のない rule として残す。
    private static func figure(_ id: String, _ title: String, _ level: Int, answer: String, blocks: [PuzzleBlock],
                               text: String, hints: [String]) -> PuzzleCard {
        PuzzleCard(id: id, title: title, genre: .insight, level: level,
                   draft: PuzzleDraft(puzzle: Puzzle(recipe: PuzzleRecipe(.rule, answer: answer), blocks: blocks), text: text, hints: hints))
    }
}
