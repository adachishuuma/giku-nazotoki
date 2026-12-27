import Foundation

/// 漢字や、ことばの言い回しを使う謎。知っている答えなら自動で作り、なければ作る人が書いたもの（recipe の ask・examples）を使う。
extension PuzzleMaker {
    // MARK: - まんなかの漢字

    /// まんなかの漢字と、まわりの漢字（上・左・右・下。空きは ""）。上と左は「□＋まんなか」、右と下は「まんなか＋□」の熟語
    public struct Compass: Equatable, Sendable {
        public var center: String
        public var around: [String]
    }

    /// 漢字 → 前に付く字・後ろに付く字
    static let jukugo: [String: (before: String, after: String)] = [
        "火": ("消点花", "山星事力"), "花": ("草生開", "見束火粉"), "山": ("火高登下", "頂林脈村"), "水": ("海雨冷香", "道車泳面"),
        "空": ("青大夜上", "気港中席"), "日": ("休毎今祝", "本光記時"), "月": ("今毎満来", "日光見"), "星": ("火水流", "空座"),
        "海": ("航近深", "外水岸草"), "車": ("電汽水風", "内道輪庫"), "道": ("水国歩鉄", "路具場順"), "地": ("土天基平", "図球面下"),
        "天": ("雨満晴", "気国才使"), "人": ("大名本友", "間気口形"), "生": ("先人学", "活物花命"), "学": ("入大見科", "校生習者"),
        "校": ("学登下母", "長門庭歌"), "本": ("日絵見基", "人物名当"), "気": ("天元人空", "分温体"), "大": ("最巨重", "人学会事"),
        "小": ("大最縮", "学鳥川"), "石": ("宝化岩", "油器炭像"), "宝": ("国財秘", "石物箱島"), "音": ("発録高雑", "楽声読色"),
        "声": ("音歌大名", "優援量"), "色": ("赤音景", "紙彩素調"), "金": ("黄現税", "色魚庫"), "木": ("大樹草土", "材工造星"),
        "土": ("国粘赤領", "地星台器"), "食": ("給朝夕外", "事品器堂"), "名": ("人有地氏", "前所物作"), "手": ("歌選相拍", "紙足話帳"),
        "足": ("手遠満不", "音元首跡"), "目": ("注科題種", "次的標前"), "口": ("入出人窓", "調実論笛"), "心": ("安中用感", "配理臓身"),
        "時": ("日同当定", "間計刻代"), "間": ("人時空中", "食接隔"), "夜": ("今昼深前", "空中道景"), "雨": ("大小梅雷", "水天量具"),
        "風": ("台強北春", "車力船景"), "雪": ("新大初積", "国原山道"), "光": ("日月観発", "線景栄沢"), "電": ("停発節充", "車話気池"),
        "力": ("体電火水", "士作学量"), "国": ("外天入王", "語歌旗"), "王": ("国女大魔", "子様冠"), "子": ("王男女親", "犬猫孫供"),
        "犬": ("子愛番名", "歯種"), "鳥": ("小白野愛", "居類肉"), "魚": ("金人鮮稚", "類屋介"), "船": ("風汽乗客", "長旅員室"),
        "島": ("半列離宝", "国民"), "箱": ("宝本重空", "庭根"), "字": ("文漢数赤", "体幕形数"), "文": ("作本名", "字化学章"),
        "話": ("会電童神", "題術"), "書": ("読図辞聖", "店道類記"), "門": ("校正専入", "番前松"), "家": ("作画民国", "族来具事"),
        "前": ("名午目", "後進回半"), "計": ("時合会家", "画算量測"),
    ]

    /// 答えの読み → 漢字
    static let kanjiOf: [String: String] = [
        "はなび": "花火", "はな": "花", "ほし": "星", "つき": "月", "ゆき": "雪", "うみ": "海", "そら": "空", "みず": "水", "ひと": "人", "いし": "石",
        "かぜ": "風", "ひかり": "光", "ふね": "船", "しま": "島", "とり": "鳥", "さかな": "魚", "いぬ": "犬", "はこ": "箱", "おうじ": "王子",
        "でんわ": "電話", "でんしゃ": "電車", "とけい": "時計", "てんき": "天気", "がっこう": "学校", "たから": "宝", "ほうせき": "宝石",
        "たからばこ": "宝箱", "たからじま": "宝島", "にんげん": "人間", "にほん": "日本", "がくせい": "学生", "かざん": "火山", "ほしぞら": "星空",
        "よぞら": "夜空", "ゆきぐに": "雪国", "しまぐに": "島国", "ふうしゃ": "風車", "くうき": "空気", "でんき": "電気", "おと": "音",
        "おとな": "大人", "こえ": "声", "て": "手", "あし": "足", "くち": "口", "こころ": "心", "よる": "夜", "あめ": "雨", "くに": "国", "き": "木",
        "つち": "土", "やま": "山", "くるま": "車", "みち": "道", "てあし": "手足", "きんぎょ": "金魚", "にんぎょ": "人魚", "こいぬ": "子犬",
        "ことり": "小鳥", "もじ": "文字", "ぶんがく": "文学", "いえ": "家", "もん": "門", "め": "目", "かね": "金", "いろ": "色", "すいしゃ": "水車",
    ]

    /// 今の作り方で使う、まんなかとまわりの漢字（作る画面の入力欄にも出す）
    public static func compass(_ recipe: PuzzleRecipe) -> [Compass] {
        let typed = (recipe.ask ?? "").filter { !$0.isWhitespace }
        let centers = (typed.isEmpty ? kanjiOf[recipe.answer.trimmingCharacters(in: .whitespacesAndNewlines)] ?? "" : typed).map(String.init)
        var rng = PuzzleRandom(recipe.seed)
        return centers.enumerated().map { i, c in
            if let e = recipe.examples, e.indices.contains(i), e[i].left == c {
                let a = e[i].right.components(separatedBy: "|")
                return Compass(center: c, around: (0..<4).map { a.indices.contains($0) ? a[$0].trimmingCharacters(in: .whitespaces) : "" })
            }
            // ほかの まんなかの字が 見えてしまわないようにする
            func pick(_ s: String?) -> [String] {
                let found = Array(rng.shuffled((s ?? "").map(String.init).filter { !centers.contains($0) }).prefix(2))
                return found + [String](repeating: "", count: 2 - found.count)
            }
            return Compass(center: c, around: pick(jukugo[c]?.before) + pick(jukugo[c]?.after))
        }
    }

    /// 自分で書いた まわりの漢字を、作り方に入れる形にする
    public static func compassExamples(_ list: [Compass]) -> [PuzzleExample] {
        list.map { PuzzleExample($0.center, $0.around.joined(separator: "|")) }
    }

    static func jukugoPaper(_ recipe: PuzzleRecipe) throws(PuzzleError) -> Paper {
        let list = compass(recipe)
        guard !list.isEmpty else { throw PuzzleError("答えを漢字で書いて、下の「まんなかの漢字」に入れてね（例：はなび → 花火）") }
        guard list.count <= 4 else { throw PuzzleError("まんなかの漢字は 4文字までにしてね") }
        var blocks: [PuzzleBlock] = []
        for (i, c) in list.enumerated() {
            guard c.around.allSatisfy({ $0.count <= 1 }) else { throw PuzzleError("まわりの漢字は、1つの欄に 1文字ずつ 入れてね") }
            guard c.around.filter({ !$0.isEmpty }).count >= 3 else { throw PuzzleError("「\(c.center)」と 2文字の熟語になる漢字を、まわりに 3つ以上 入れてね") }
            let a = c.around
            func cell(_ s: String) -> PuzzleCell { s.isEmpty ? PuzzleCell() : PuzzleCell(s) }
            func arrow(_ s: String, _ of: String) -> PuzzleCell { of.isEmpty ? PuzzleCell() : PuzzleCell(s) }
            let e = PuzzleCell()
            blocks.append(PuzzleBlock(rows: [
                [e, e, cell(a[0]), e, e], [e, e, arrow("↓", a[0]), e, e],
                [cell(a[1]), arrow("→", a[1]), PuzzleCell(circled(i + 1)), arrow("→", a[2]), cell(a[2])],
                [e, e, arrow("↓", a[3]), e, e], [e, e, cell(a[3]), e, e],
            ].filter { !$0.allSatisfy { $0.text == nil } }, style: .plain))
        }
        blocks.append(PuzzleBlock(text: list.indices.map { circled($0 + 1) }.joined() + " ＝ ？"))
        let a = list[0].around
        let words = [a[0], a[1]].filter { !$0.isEmpty }.map { "「\($0)□」" } + [a[2], a[3]].filter { !$0.isEmpty }.map { "「□\($0)」" }
        return (blocks, "矢印の むきに 読むと、どれも 2文字の ことばになる。",
                ["①は \(words.prefix(3).joined())。おなじ漢字が 1つ 入るよ",
                 list.enumerated().map { "\(circled($0 + 1))は \($1.center)" }.joined(separator: "、") + (list.count > 1 ? "。つづけて 読もう" : "。ひらがなで なんと読む？")])
    }

    // MARK: - 漢字の計算

    /// 読み・漢字・式（＋ と － だけ）
    static let sums: [(name: String, kanji: String, formula: String)] = [
        ("はやし", "林", "木＋木"), ("おとこ", "男", "田＋力"), ("ほし", "星", "日＋生"), ("いわ", "岩", "山＋石"), ("はたけ", "畑", "火＋田"),
        ("まち", "町", "田＋丁"), ("くじら", "鯨", "魚＋京"), ("いし", "石", "岩－山"), ("もり", "森", "林＋木"), ("あね", "姉", "女＋市"),
        ("いもうと", "妹", "女＋未"), ("とき", "時", "日＋寺"), ("はれ", "晴", "日＋青"), ("てら", "寺", "時－日"), ("とり", "鳥", "鳴－口"),
        ("おと", "音", "立＋日"), ("やみ", "闇", "門＋音"), ("あいだ", "間", "門＋日"), ("ほのお", "炎", "火＋火"), ("むら", "村", "木＋寸"),
        ("まつ", "松", "木＋公"), ("うめ", "梅", "木＋毎"), ("いた", "板", "木＋反"), ("つくえ", "机", "木＋几"), ("はしら", "柱", "木＋主"),
        ("えだ", "枝", "木＋支"), ("もも", "桃", "木＋兆"), ("たい", "鯛", "魚＋周"), ("いわし", "鰯", "魚＋弱"), ("どう", "銅", "金＋同"),
        ("かがみ", "鏡", "金＋竟"), ("はり", "針", "金＋十"), ("くもり", "曇", "日＋雲"), ("かみなり", "雷", "雨＋田"), ("くも", "雲", "雨＋云"),
        ("しも", "霜", "雨＋相"), ("ふえ", "笛", "竹＋由"), ("はこ", "箱", "竹＋相"), ("にじ", "虹", "虫＋工"), ("か", "蚊", "虫＋文"),
        ("まご", "孫", "子＋系"), ("つき", "月", "明－日"), ("ひ", "日", "時－寺"), ("やま", "山", "岩－石"), ("き", "木", "林－木"),
        ("た", "田", "男－力"), ("ちから", "力", "男－田"), ("くち", "口", "鳴－鳥"), ("おんな", "女", "好－子"), ("こ", "子", "好－女"),
        ("もん", "門", "間－日"), ("さかな", "魚", "鯨－京"), ("あめ", "雨", "雷－田"), ("たけ", "竹", "箱－相"), ("むし", "虫", "蚊－文"),
        ("かね", "金", "銅－同"), ("え", "絵", "糸＋会"), ("かみ", "紙", "糸＋氏"), ("はなし", "話", "言＋舌"), ("し", "詩", "言＋寺"),
        ("てつ", "鉄", "金＋失"), ("すず", "鈴", "金＋令"), ("いき", "息", "自＋心"), ("こな", "粉", "米＋分"), ("えき", "駅", "馬＋尺"),
        ("はと", "鳩", "九＋鳥"), ("さか", "坂", "土＋反"), ("しろ", "城", "土＋成"), ("すな", "砂", "石＋少"), ("あかり", "灯", "火＋丁"),
    ]

    static func kanjiSum(_ recipe: PuzzleRecipe, _ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        let known = sums.first { $0.name == letters.joined() }
        let typed = (recipe.ask ?? "").filter { !$0.isWhitespace }.map { ["+": "＋", "-": "－", "ー": "－", "−": "－", "‐": "－"][String($0)] ?? String($0) }.joined()
        func show(_ f: String) -> String { f.map { "＋－".contains($0) ? " \($0) " : String($0) }.joined() }
        var formula = typed
        if typed.isEmpty {
            guard let known else { throw PuzzleError("アプリが まだ知らない漢字です。下の「漢字の式」を 自分で書いてね（例：日＋生）") }
            formula = known.formula
            // 「日＋生」の「日」を「時－寺」にかえて、むずかしくする
            if formula.contains("＋") {
                let first = String(formula.first!)
                let hard = sums.filter { $0.kanji == first && $0.formula.contains("－") && !$0.formula.contains(known.kanji) && !$0.formula.contains(formula.last!) }
                if !hard.isEmpty { formula = hard[rng.next(hard.count)].formula + formula.dropFirst() }
            }
        } else {
            guard typed.contains("＋") || typed.contains("－"), !"＋－".contains(typed.last!), !"＋－".contains(typed.first!) else {
                throw PuzzleError("漢字の式は「日＋生」や「時－寺＋生」のように 書いてね")
            }
        }
        let easy = rng.shuffled(sums.prefix(7).filter { $0.name != letters.joined() && $0.formula != formula })
        let shown = Array(easy.prefix(2)) + [sums[7].name == letters.joined() ? sums[13] : sums[7]]
        return (shown.map { PuzzleBlock(text: "\(show($0.formula)) → \($0.name)") } + [PuzzleBlock(text: "\(show(formula)) → ？")],
                "むかしの人の、ふしぎな 計算。",
                ["漢字を くっつけたり、はがしたり してみよう",
                 known != nil && typed.isEmpty ? "できる漢字は「\(known!.kanji)」。ひらがなで なんと読む？" : "＋は くっつける、－は はがす。できた漢字を ひらがなで 読もう"])
    }

    // MARK: - われた漢字

    static let splits: [(kanji: String, kana: String)] = [
        ("外", "たと"), ("加", "かろ"), ("名", "たろ"), ("公", "はむ"), ("多", "たた"), ("仏", "いむ"), ("化", "いひ"), ("左", "なえ"), ("右", "なろ"),
        ("台", "むろ"), ("仁", "いに"), ("功", "えか"), ("只", "ろは"), ("穴", "うは"), ("江", "しえ"), ("竹", "けけ"),
        ("空", "うはえ"), ("花", "さいひ"), ("芸", "さにむ"), ("佐", "いなえ"), ("治", "しむろ"), ("宏", "うなむ"), ("品", "ろろろ"),
        ("力", "か"), ("夕", "た"), ("口", "ろ"), ("工", "え"), ("二", "に"), ("八", "は"), ("千", "ち"), ("三", "み"), ("才", "お"),
    ]

    static func kanjiSplit(_ recipe: PuzzleRecipe, _ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        let answer = letters.joined()
        let typed = (recipe.ask ?? "").filter { !$0.isWhitespace }.map(String.init)
        /// 使う漢字がいちばん少ない分け方
        func cut(_ s: Substring) -> [String]? {
            if s.isEmpty { return [] }
            return splits.filter { s.hasPrefix($0.kana) }.compactMap { p in cut(s.dropFirst(p.kana.count)).map { [p.kanji] + $0 } }.min { $0.count < $1.count }
        }
        let ask = typed.isEmpty ? cut(answer[...]) : typed
        guard let ask else { throw PuzzleError("アプリが知っている漢字では 作れません。下の「われる漢字」を 自分で書いてね（例：はむ → 公）") }
        let shown = rng.shuffled(splits.filter { $0.kana.count == 2 && !ask.contains($0.kanji) && $0.kana != answer }).prefix(3)
        return (shown.map { PuzzleBlock(text: "\($0.kanji) → \($0.kana)") } + [PuzzleBlock(text: "\(ask.joined(separator: " ")) → ？")],
                "漢字を われば、べつの 文字が 見える。",
                ["漢字の中に、カタカナが かくれているよ",
                 "\(shown[0].kanji) ＝ \(shown[0].kana.map { katakana($0) }.joined(separator: " ＋ "))。「\(ask[0])」も おなじように わけてみよう"])
    }

    private static func katakana(_ c: Character) -> String { String(c).applyingTransform(.hiraganaToKatakana, reverse: false) ?? String(c) }

    // MARK: - きえた文字

    /// 順番のあるものの、名前の 1 文字目。closed は、言い方が 2 つあって消せない場所
    static let series: [(sign: String, name: String, heads: String, closed: Set<Int>)] = [
        ("🪐", "太陽に近い順の 星", "すきちかもどてか", []), ("📅", "曜日", "げかすもきどに", []), ("🌈", "にじの色", "あだきみああむ", []),
        ("🐭", "えと", "ねうとうたみうひさといい", []), ("🔢", "数", "いにさしごろしはきじ", [3, 6, 8]), ("🍁", "季節", "はなあふ", []),
        ("🎵", "ドレミ", "どれみふぁそらしど", [4]), ("1日", "ついたち から とおか まで", "つふみよいむなよこと", []),
    ]

    /// きえた文字にできる文字（どれかの並びに出てくるもの）。五十音の順
    public static let sequenceLetters: [String] = {
        let all = series.flatMap { s in s.heads.enumerated().filter { !s.closed.contains($0.offset) }.map { String($0.element) } }
        return Set(all).sorted()
    }()

    static func sequences(_ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        let bad = letters.filter { !sequenceLetters.contains($0) }
        guard bad.isEmpty else {
            throw PuzzleError("「\(Set(bad).sorted().joined(separator: "・"))」は この謎では 使えません。使える文字：\(sequenceLetters.joined())")
        }
        var ids: [String] = []
        for l in letters where !ids.contains(l) { ids.append(l) }
        var rows: [(sign: String, name: String, cells: [String])] = []
        for (n, l) in ids.enumerated() {
            let mark = circled(n + 1)
            // まだ使っていない並びを先に。なければ、もう出ている並びから もう 1 文字けす
            let fits = rng.shuffled(series.filter { s in s.heads.enumerated().contains { String($1) == l && !s.closed.contains($0) } })
            if let s = fits.first(where: { s in !rows.contains { $0.sign == s.sign } }) {
                var cells = s.heads.map(String.init)
                cells[cells.indices.first { cells[$0] == l && !s.closed.contains($0) }!] = mark
                rows.append((s.sign, s.name, cells))
            } else {
                let r = rows.indices.first { r in fits.contains { $0.sign == rows[r].sign } }!
                let closed = series.first { $0.sign == rows[r].sign }!.closed
                rows[r].cells[rows[r].cells.indices.first { rows[r].cells[$0] == l && !closed.contains($0) }!] = mark
            }
        }
        return ([PuzzleBlock(rows: rows.map { [PuzzleCell($0.sign), PuzzleCell($0.cells.joined())] }, style: .plain),
                 PuzzleBlock(text: letters.map { circled(ids.firstIndex(of: $0)! + 1) }.joined() + " ＝ ？")],
                "きまった順に ならぶ ものたち。\(ids.count)つの文字が きえている。",
                ["名前の 1文字目だけを、順に ならべたものだよ",
                 rows.map { "\($0.sign)は \($0.name)。" }.joined() + "きえた文字を 番号の順に 読もう"])
    }

    // MARK: - とどいた手紙

    /// 「AがB」と読めるもの：A を B に読みかえる
    static let swaps: [(sign: String, name: String, from: Character, to: Character)] = [
        ("✉️", "てがみ", "て", "み"), ("👓", "めがね", "め", "ね"), ("🪞", "かがみ", "か", "み"), ("😊", "えがお", "え", "お"),
        ("9月", "くがつ", "く", "つ"), ("東", "ひがし", "ひ", "し"),
    ]

    static func letter(_ recipe: PuzzleRecipe, _ letters: [String], _ rng: inout PuzzleRandom) throws(PuzzleError) -> Paper {
        let typed = (recipe.ask ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let plain = typed.isEmpty ? "あんごうは " + letters.joined() : typed
        guard plain.count <= 40 else { throw PuzzleError("なぞなぞの文は 40文字までにしてね") }
        // もとの文に A があると、読みかえが あいまいになる
        let fits = swaps.filter { s in (typed.isEmpty ? letters.joined() : plain).contains(s.to) && !plain.contains(s.from) }
        guard !fits.isEmpty else {
            throw PuzzleError(typed.isEmpty
                ? "この答えだと 暗号にできる文字が ありません。答えが「\(letters.joined())」になる なぞなぞの文を、下に 書いてね"
                : "なぞなぞの文に「み・ね・お・つ・し」の どれかを、ひらがなで 入れてね（「み」を入れるなら「て」か「か」を 使わない など）")
        }
        let s = fits[rng.next(fits.count)]
        return ([PuzzleBlock(text: s.sign), PuzzleBlock(text: String(plain.map { $0 == s.to ? s.from : $0 }))],
                "この 手紙は、そのまま 読んでも わからない。",
                ["「\(s.sign)」を ひらがなで 書いて、よく見よう", "\(s.from) が \(s.to)。「\(s.from)」を「\(s.to)」に かえて 読もう"])
    }
}
