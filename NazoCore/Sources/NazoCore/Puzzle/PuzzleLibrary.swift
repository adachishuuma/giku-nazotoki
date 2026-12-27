import Foundation

/// できあがっている謎。選ぶだけで使える（中身はすべて自作）。
public struct PuzzleCard: Equatable, Sendable, Identifiable {
    public enum Genre: String, CaseIterable, Sendable {
        case insight, cipher, logic

        public var label: String {
            switch self {
            case .insight: "ひらめき"
            case .cipher: "暗号"
            case .logic: "論理パズル"
            }
        }
    }

    public var id: String
    public var title: String
    public var genre: Genre
    /// むずかしさ 1〜5。1・2 = はじめから あった 謎、3〜5 = あとから 足した 謎（3 = ひらめき 1回、4 = 2段階、5 = 知識や 根気も いる）
    public var level: Int
    public var draft: PuzzleDraft
}

public enum PuzzleLibrary {
    public static let cards: [PuzzleCard] = insight + cipher + logic

    private static func rule(_ id: String, _ title: String, _ level: Int, _ rows: [(String, String)], ask: String, answer: String,
                             text: String, hints: [String], genre: PuzzleCard.Genre = .insight) -> PuzzleCard {
        let recipe = PuzzleRecipe(.rule, answer: answer, examples: rows.map { PuzzleExample($0.0, $0.1) }, ask: ask)
        return made(id, title, genre, level, recipe, text: text, hints: hints)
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
        // ★1
        figure("dice", "海賊の サイコロ", 1, answer: "41",
             blocks: [PuzzleBlock(rows: [["⚀", "→", "6"], ["⚁", "→", "5"], ["⚃", "→", "3"]].map { $0.map { PuzzleCell($0) } }, style: .plain),
                      PuzzleBlock(rows: [["⚂", "⚅", "→", "？"].map { PuzzleCell($0) }], style: .plain)],
             text: "サイコロの ひみつを 知っているか？", hints: ["見えない所にも 数字が あるよ", "サイコロの うらがわの数。たすと 7になる"]),
        figure("spiral", "かたつむりの なぞ", 1, answer: "ひとで",
               blocks: [grid(["うみに", "は？い", "しほる"]), PuzzleBlock(text: "🐌")],
               text: "かたつむりのように、ぐるりと 読め。", hints: ["左上から、外がわを ぐるっと 回って まんなかへ", "「うみにいる ほしは？」手が 5本ある 生きものだよ"]),

        // ★2
        rule("zodiac", "動物たちの 行列", 2, [("🐭", "1"), ("🐮", "2"), ("🐯", "3")], ask: "🐵 ＋ 🐰", answer: "13",
             text: "動物たちが、年の順に ならんでいる。", hints: ["お正月に 主役になる 動物たち", "ね・うし・とら・う・たつ・み・うま・ひつじ・さる…と 数えよう"]),
        rule("strokes", "ふでの あと", 2, [("し", "1"), ("こ", "2"), ("さ", "3"), ("いし", "3")], ask: "つくえ", answer: "4",
             text: "ふでが 紙に おりた あとを 数えろ。", hints: ["文字を ゆっくり 書いてみよう", "ひらがなの 画数を たした数だよ"]),

        // ★3
        rule("clock", "とまった 時間", 3, [("3 ＋ 4", "7"), ("8 ＋ 6", "2"), ("11 ＋ 11", "10")], ask: "9 ＋ 8", answer: "5",
             text: "この たし算は、まちがっていない。", hints: ["12より 大きい数が 出てこないのは なぜ？", "9時の 8時間後は、なん時？"]),
        rule("kanjicalc", "石にきざまれた 計算", 3, [("木 ＋ 木", "はやし"), ("岩 － 山", "いし"), ("町 － 丁 ＋ 力", "おとこ")], ask: "時 － 寺 ＋ 生", answer: "ほし",
             text: "むかしの人の、ふしぎな 計算。", hints: ["漢字を くっつけたり、はがしたり してみよう", "「時」から「寺」を とると「日」。日 と 生 を くっつけると…？"]),
        rule("katakana", "われた 漢字", 3, [("外", "たと"), ("加", "かろ"), ("名", "たろ")], ask: "公", answer: "はむ",
             text: "漢字を われば、べつの 文字が 見える。", hints: ["漢字の中に、カタカナが かくれているよ", "外 ＝ タ ＋ ト。公は 上と下に わけてみよう"]),
        figure("fukase", "番号の ふだ", 3, answer: "かたな",
               blocks: [plain([["🐟", "＝", "①②③"], ["🍆", "＝", "③④"], ["🍉", "＝", "④⑤②"], ["🥁", "＝", "⑥⑤⑦"]]),
                        PuzzleBlock(text: "②⑥③ ＝ ？")],
               text: "おなじ番号には、おなじ文字が 入る。", hints: ["①②③には「さかな」が 入るよ", "なす・すいか・たいこ。それぞれの番号の 文字を ならべよう"]),
        figure("shiritori", "ちらばった 絵ふだ", 3, answer: "たからばこ",
               blocks: [plain([["👓", "🐿️", "🐱", "🍉", "🐢"], ["ば", "た", "こ", "か", "ら"]])],
               text: "絵ふだを つなげて、1れつに ならべなおせ。", hints: ["絵の名前で、ある あそびが できるよ", "しりとりの順に ならべて、下の文字を 読もう。さいしょは りす"]),

        // ★4
        figure("select", "のこりものの ことば", 4, answer: "ろうそく",
               blocks: [grid(["にうぴく", "ろまとり", "えわそり", "ひんわつ"]), PuzzleBlock(text: "🌻　🐔　✏️　？")],
               text: "左から右へ、1れつから 1文字ずつ。どの文字も つかうのは 1回だけ。", hints: ["まずは ひ・ま・わ・り を さがして けそう", "にわとり と えんぴつ も けすと、4文字 のこるよ"]),
        figure("wado", "まんなかの 漢字", 4, answer: "はなび",
               blocks: [plain(["　　生　　", "　　↓　　", "草→①→見", "　　↓　　", "　　束　　"].map { $0.map(String.init) }),
                        plain(["　　点　　", "　　↓　　", "消→②→山", "　　↓　　", "　　星　　"].map { $0.map(String.init) }),
                        PuzzleBlock(text: "①② ＝ ？")],
               text: "矢印の むきに 読むと、どれも 2文字の ことばになる。", hints: ["①は「□見」「□束」、②は「□山」「□星」。1つの漢字が 入るよ", "①は 花、②は 火。つづけて 読もう"]),

        // ★5
        figure("sequences", "きえた 3文字", 5, answer: "ちかみち",
               blocks: [plain([["🪐", "すき①かもどてか"], ["📅", "げ②すもきどに"], ["🌈", "あだき③ああむ"]]),
                        PuzzleBlock(text: "①②③① ＝ ？")],
               text: "きまった順に ならぶ ものたち。3つの文字が きえている。", hints: ["それぞれ、名前の 1文字目だけを ならべたものだよ", "星は すいせい・きんせい…、曜日は 月・火…、にじは 赤・だいだい…"]),
    ]

    private static let cipher: [PuzzleCard] = [
        // ★1
        made("arrows", "冒険の きろく", .cipher, 1, PuzzleRecipe(.arrows, answer: "ふなのり", seed: 5)),
        made("rooms", "文字の 部屋", .cipher, 1, PuzzleRecipe(.rooms, answer: "こうもり", seed: 4)),

        // ★2
        made("shift", "すりかえられた ことば", .cipher, 2, PuzzleRecipe(.shift, answer: "まくら", seed: 1)),
        made("address", "ことばの 住所", .cipher, 2, PuzzleRecipe(.address, answer: "ほんだな", seed: 6)),

        // ★3
        rule("flick", "ゆびさきの 呪文", 3, [("2 ←", "き"), ("8 ↓", "よ"), ("6 →", "へ")], ask: "4 ↓　2 →　1 ←", answer: "とけい",
             text: "いつもの 板の上で、ゆびを すべらせろ。", hints: ["スマホで ひらがなを 打つときを 思い出そう", "数字は キーの場所、矢印は フリックの むき。4は「た」、2は「か」、1は「あ」"], genre: .cipher),
        figure("letter", "とどいた 手紙", 3, answer: "きた",
               blocks: [PuzzleBlock(text: "✉️"), PuzzleBlock(text: "てなての ぎゃくは、どっち？")],
               text: "この 手紙は、そのまま 読んでも わからない。", hints: ["✉️ を ひらがなで 書いて、よく見よう", "て が み。「て」を「み」に かえて 読もう"], genre: .cipher),

        // ★4
        rule("fraction", "26ぶんの 動物", 4, [("4/26　15/26　7/26", "🐶"), ("2/26　5/26　5/26", "🐝")], ask: "6/26　15/26　24/26", answer: "きつね",
             text: "26こで ひとそろいの、文字が ある。", hints: ["26文字 あるものと いえば、アルファベット", "4番目は D、15番目は O、7番目は G。DOG ＝ 🐶"], genre: .cipher),

        // ★5
        figure("missing", "いない だれか", 5, answer: "かなぼう",
               blocks: [grid(["てちとつ", "のねなに", "こくかけ"]), PuzzleBlock(text: "たおたにに □□□□")],
               text: "上の 3だんには、1文字ずつ たりない。それが 下を 読む カギだ。", hints: ["た行・な行・か行。いない文字を 上から 読もう", "「たぬき」＝ た を ぬく。のこりは 有名な ことわざだよ"], genre: .cipher),
    ]

    private static let logic: [PuzzleCard] = [
        // ★1
        made("maze", "うそつきの 迷路", .logic, 1, PuzzleRecipe(.maze, answer: "かいぞく", seed: 7, size: 6)),
        made("sudoku6", "数独の とびら", .logic, 1, PuzzleRecipe(.sudoku, answer: "らんぷ", seed: 9, size: 6)),

        // ★2
        made("sudoku9", "海賊王の 数独", .logic, 2, PuzzleRecipe(.sudoku, answer: "おうかん", seed: 10, size: 9)),

        // ★4
        figure("chests", "3つの 宝箱", 4, answer: "あお",
               blocks: [plain([["あか", "「宝は この箱の 中」"], ["あお", "「宝は この箱には ない」"], ["きいろ", "「宝は あかには ない」"]])],
               text: "ほんとうの ことが 書いてある 箱は、1つだけ。宝は なに色の 箱？", hints: ["宝が あかに あるとしたら、ほんとうの箱は いくつ？", "あか・あお・きいろ、それぞれに 宝があるとして ためそう。ほんとうが 1つに なるのは？"], genre: .logic),

        // ★5
        figure("safe", "3けたの 金庫", 5, answer: "725",
               blocks: [plain([["742", "◎○"], ["107", "○"], ["736", "◎"], ["354", "○"]])],
               text: "◎は 数字も 場所も 正しい。○は 数字だけ 正しくて、場所が ちがう。印の数だけ 正しい数字が ある。", hints: ["736の ◎は、どの数字かな？ 742や 107と くらべよう", "はじめは 7。のこりは 742と 354から 1つずつ えらぼう"], genre: .logic),
    ]

    private static func grid(_ rows: [String]) -> PuzzleBlock {
        PuzzleBlock(rows: rows.map { $0.map { PuzzleCell(String($0)) } }, style: .table)
    }

    private static func plain(_ rows: [[String]]) -> PuzzleBlock {
        PuzzleBlock(rows: rows.map { $0.map { PuzzleCell($0) } }, style: .plain)
    }

    /// 図を手で書いた謎。作り方では作り直せないので、例のない rule として残す。
    private static func figure(_ id: String, _ title: String, _ level: Int, answer: String, blocks: [PuzzleBlock],
                               text: String, hints: [String], genre: PuzzleCard.Genre = .insight) -> PuzzleCard {
        PuzzleCard(id: id, title: title, genre: genre, level: level,
                   draft: PuzzleDraft(puzzle: Puzzle(recipe: PuzzleRecipe(.rule, answer: answer), blocks: blocks), text: text, hints: hints))
    }
}