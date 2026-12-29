import Foundation

/// 宝さがしのもと。物語・謎・仕掛けがはじめから入っていて、作る人は部屋に置くだけで遊べる（中身は自由に直せる）。
public enum TreasureHunt: String, CaseIterable, Sendable {
    /// 小問 3 つ＋大謎
    case small
    /// 小問 6 つ＋大謎
    case large
    /// 時間の仕掛けだけの小問 3 つ＋大謎
    case time
    /// 部屋の時刻と、時刻で姿が変わる物を使う小問 3 つ＋大謎
    case room
    /// 100年前・いま・50年後・100年後を行き来する小問 3 つ＋大謎。過去にしたことが未来に残る
    case era

    public func course(id: String) -> Course {
        if self == .time { return Self.timeCourse(id: id) }
        if self == .room { return Self.roomCourse(id: id) }
        if self == .era { return Self.eraCourse(id: id) }
        var turns = [Self.turn1]
        if self == .large { turns.append(Self.turn2) }
        let finaleText = self == .small
            ? "海賊からの最後の問題だ！ 3つの謎の答えの、文字の数を ぜんぶたすと いくつ？"
            : "海賊からの最後の問題だ！ 2つの合言葉の、文字の数を たすと いくつ？"
        var c = Course(
            id: id, title: "海賊の宝をさがせ！",
            story: "むかし、海賊がこの部屋に宝箱をかくした。\n謎を解いてカギのかけらを集め、宝箱を開けよう！",
            timeLimitSec: self == .small ? 900 : 1800,
            turns: turns,
            finale: Finale(id: "q_final", title: "海賊の宝箱", prompt: Prompt(text: finaleText), answers: ["7", "なな"],
                           hints: ["「こたえ」を見て、指で数えてみよう", self == .small ? "たまご（3）＋かさ（2）＋そら（2）" : "たから（3）＋ほうせき（4）"],
                           place: "p_final")
        )
        for q in turns.flatMap(\.questions) {
            c.places.append(Place(id: q.place!, label: Self.labels[q.id]!, mode: .hand))
        }
        c.places.append(Place(id: "p_final", label: "部屋のすみ", mode: .hand))
        // 仕掛けは全部の謎には付けない
        c.setReveal(Reveal(.look), for: "q_2")
        c.setReveal(Reveal(.rub), for: "q_3")
        if self == .large {
            c.setReveal(Reveal(.approach), for: "q_5")
            c.setReveal(Reveal(.chest), for: "q_6")
        }
        // カギのかけらの 1 つは、部屋に隠しておき、遊ぶ人が探して拾う
        c.places.append(Place(id: "p_key", label: "宝箱のカギの場所", mode: .hand))
        c.setReveal(Reveal(.keyChest, keyFrom: self == .small ? ["q_1"] : ["q_3", "q_4"], keyPlace: "p_key"), for: "q_final")
        return c
    }

    /// ふしぎな時計（氷・影・日付）と、じわじわ手がかりを使う
    private static func timeCourse(id: String) -> Course {
        let questions = [
            question(1, "小問A", "だれよりも 早く「朝だ！」と 知らせる。羽は あるのに、空は とべない。だれ？", "にわとり", ["たまごを うむよ", "に○と○"]),
            question(2, "小問B", "夜中に「うらめしや〜」。足が 見えないのは だれ？", "おばけ", ["暗い所が 好き", "お○け"]),
            question(3, "小問C", "氷の中で ひえていた 夏の くだもの。外は みどりの しまもよう、中は まっ赤。なに？", "すいか", ["目かくしをして 棒で わるよ", "す○か"]),
        ]
        var c = Course(
            id: id, title: "時の番人と 止まった部屋",
            story: "この部屋の 時間は、時の番人に こわされてしまった。\n変わっていく 時間を 読みとって、外の世界へ もどろう！",
            timeLimitSec: 900,
            turns: [Turn(id: "t_1", title: "ターン1", questions: questions,
                         join: JoinRule([JoinPick(question: "q_1", index: 3), JoinPick(question: "q_2", index: 3), JoinPick(question: "q_3", index: 2)]),
                         answers: ["とけい"], onSolved: [.nextTurn])],
            finale: Finale(id: "q_final", title: "時の番人", prompt: Prompt(text: "時の番人からの 最後の問題だ！ 時計の 短い針が 9を さしている。8時間たつと、短い針は どの数字を さす？"),
                           answers: ["5", "ご"], hints: ["時計の絵を かいて、1つずつ 進めてみよう", "9の次は 10、11、12、そして 1…"], place: "p_final")
        )
        c.places = questions.map { Place(id: $0.place!, label: labels[$0.id]!, mode: .hand) } + [Place(id: "p_final", label: "部屋のすみ", mode: .hand)]
        c.setTimedClues(TimedClues([TimedClues.countToken, TimedClues.firstToken, "コケコッコー！"], seconds: 30), for: "q_1")
        c.setReveal(Reveal(.clock, clock: ClockSetting(start: 9, hours: 3, scene: .shadow)), for: "q_2")
        c.setReveal(Reveal(.clock, clock: ClockSetting(start: 8, hours: 4, scene: .ice)), for: "q_3")
        c.setReveal(Reveal(.clock, clock: ClockSetting(start: 22, hours: 4, scene: .date)), for: "q_final")
        c.refreshReveals()
        return c
    }

    /// 部屋の時刻を行き来して解く。花びんの姿が、謎の答えと宝箱のカギになる
    private static func roomCourse(id: String) -> Course {
        let questions = [
            question(1, "小問A", "雨が やんだあと、空に かかる 7つの 色の 橋。なに？", "にじ", ["赤・だいだい・黄・緑…", "に○"]),
            question(2, "小問B", "田んぼで ケロケロ 大合唱。ぴょんと とぶのは だれ？", "かえる", ["子どもの ころは おたまじゃくし", "か○る"]),
            question(3, "小問C", "花びんの 花が さくとき、花びらに 書いてある 数字は いくつ？", "さん", ["花は 夜には さかないよ。時計で 時刻を 変えてみよう", "1、2 の 次"]),
        ]
        var c = Course(
            id: id, title: "うつりかわる部屋",
            story: "この部屋は、時計の 針を 動かすと、朝にも 夜にも なる。\n時間を 行ったり 来たりして、かくされた 出口を 見つけよう！",
            timeLimitSec: 900,
            turns: [Turn(id: "t_1", title: "ターン1", questions: questions,
                         join: JoinRule([JoinPick(question: "q_1", index: 2), JoinPick(question: "q_2", index: 1), JoinPick(question: "q_3", index: 2)]),
                         answers: ["じかん"], onSolved: [.nextTurn])],
            finale: Finale(id: "q_final", title: "時の宝箱", prompt: Prompt(text: "さいごの 問題だ！ 午後11時から 3時間 たつと、午前 何時？"),
                           answers: ["2", "に"], hints: ["時計の 針を 3つ 進めてみよう", "12時を こえると、また 1時から"], place: "p_final")
        )
        c.places = questions.map { Place(id: $0.place!, label: labels[$0.id]!, mode: .hand) }
            + [Place(id: "p_vase", label: "花びんの場所", mode: .hand), Place(id: "p_final", label: "部屋のすみ", mode: .hand)]
        c.turns[0].questions[2].answers.append("3")
        c.setRoomStart(8)
        c.setReveal(Reveal(.look, guide: "お日さまが 高い ころだけ、だれかの 視線を 待っている 場所が ある…", hours: RoomHours(10, 15)), for: "q_1")
        c.setReveal(Reveal(.rub, guide: "月が のぼると、ほこりの 下から 鳴き声が する…", hours: RoomHours(18, 4)), for: "q_2")
        c.setReveal(Reveal(.keyChest, guide: "かたく 閉ざされた 宝箱。カギは、花が 命を おえるとき あらわれる…",
                           hint: "花びんの 花が かれる 夜に、カギが 見つかるよ。カギは「部屋で使う」で 宝箱へ"), for: "q_final")
        c.setProp(TimeProp(id: "vase", name: "花びん", place: "p_vase", looks: [
            TimeLook(from: 5, emoji: "🌱", text: "小さな つぼみが ある。まだ さかないみたい"),
            TimeLook(from: 10, emoji: "🌻", text: "花が さいた！ 花びらに「3」と 書いてある"),
            TimeLook(from: 18, emoji: "🥀", text: "花が かれて しまった…", item: "key:q_final"),
        ]))
        return c
    }

    /// 時代を行き来して解く。
    /// ・100年前の壁に数字を書く → いまは一部が消える → 100年後にくずれて、数字の石が手に入る → 石ばんにはめると謎が出る
    /// ・50年後に育った植物が、壁の穴の箱に届く → 箱はさびて開かない → 時間を戻すと新品になって開き、カギが手に入る → 扉が開く
    private static func eraCourse(id: String) -> Course {
        let questions = [
            question(1, "小問A", "冬に こたつで 食べたくなる、オレンジ色の くだもの。なに？", "みかん", ["皮を むいて 食べるよ", "み○ん"]),
            question(2, "小問B", "春に ピンクの 花が さく木。なに？", "さくら", ["お花見を するよ", "さ○ら"]),
            question(3, "小問C", "じゃんけんの「グー」は、何の 形？", "いし", ["かたくて、道に おちている", "い○"]),
        ]
        var c = Course(
            id: id, title: "時をこえる部屋",
            story: "この部屋の 時計は、100年前にも 100年後にも つながっている。\n昔に したことは、未来に のこる。時をこえて 扉を あけよう！",
            timeLimitSec: 1200,
            turns: [Turn(id: "t_1", title: "ターン1", questions: questions,
                         join: JoinRule([JoinPick(question: "q_1", index: 1), JoinPick(question: "q_2", index: 3), JoinPick(question: "q_3", index: 1)]),
                         answers: ["みらい"], onSolved: [.nextTurn])],
            finale: Finale(id: "q_final", title: "時の扉", prompt: Prompt(text: "扉の おくからの 最後の問題だ！ 「100年前」から「50年後」まで、ぜんぶで 何年？"),
                           answers: ["150", "ひゃくごじゅう"], hints: ["まず、100年前から いままでは 何年？", "100年と 50年を たそう"], place: "p_final")
        )
        c.places = [Place(id: "p_1", label: "机の上", mode: .hand), Place(id: "p_2", label: "石ばんの場所", mode: .hand), Place(id: "p_3", label: "まどのそば", mode: .hand),
                    Place(id: "p_wall", label: "古い壁", mode: .hand), Place(id: "p_plant", label: "穴のある壁", mode: .hand), Place(id: "p_final", label: "扉の場所", mode: .hand)]
        c.items = [ItemDef(id: "i_stone", name: "数字の石", icon: "🪨"), ItemDef(id: "i_box", name: "さびた箱", icon: "📦"), ItemDef(id: "i_key", name: "扉のカギ", icon: "🗝️")]
        c.setRoomStart(0)
        c.setEras([-100, 0, 50, 100])
        c.setRoomStart(1)
        c.setReveal(Reveal(.look, guide: "ずっと ずっと 先の 未来で、だれかの 視線を 待っている 場所が ある…", hours: RoomHours(3, 3)), for: "q_3")
        c.setProp(TimeProp(id: "wall", name: "壁", place: "p_wall", looks: [
            TimeLook(from: 0, emoji: "🧱", text: "できたばかりの 壁だ。字が 書けそう"),
            TimeLook(from: 1, emoji: "🏚️", text: "古くて ボロボロの 壁。いまは 字を 書いても くずれそう"),
            TimeLook(from: 3, emoji: "🌫️", text: "壁は くずれて、すなに なってしまった"),
        ], change: PropChange(hours: RoomHours(0, 0), text: "壁に 大きく「7」と 書いた！ この字は、未来に どうなる？", looks: [
            TimeLook(from: 0, emoji: "7️⃣", text: "書いたばかりの「7」が ある"),
            TimeLook(from: 1, emoji: "🏚️", text: "字が 一部 きえて、うすく のこっている"),
            TimeLook(from: 3, emoji: "🪨", text: "壁が くずれて、石の かけらが おちている", item: "i_stone"),
        ])))
        c.setProp(TimeProp(id: "tablet", name: "石ばん", place: "p_2", looks: [
            TimeLook(from: 0, emoji: "🕳️", text: "石ばんに、あなが あいている。数字の 石が はまりそう"),
        ], change: PropChange(hours: RoomHours(0, 3), item: "i_stone", takes: true, text: "石が ぴったり はまった！ 謎が あらわれた！", looks: [
            TimeLook(from: 0, emoji: "🔆", text: "石ばんが 光っている"),
        ])))
        c.setProp(TimeProp(id: "plant", name: "植物", place: "p_plant", looks: [
            TimeLook(from: 0, emoji: "🟫", text: "土に、タネが うまっているみたい"),
            TimeLook(from: 1, emoji: "🌱", text: "小さな 芽。壁の 高い所に 穴が あるけど、手が とどかない"),
            TimeLook(from: 2, emoji: "🌳", text: "大きく 育って、壁の 穴まで とどいている！", item: "i_box"),
            TimeLook(from: 3, emoji: "🪵", text: "かれて、たおれてしまった"),
        ]))
        c.setItemChange(ItemChange(id: "box", item: "i_box", hours: RoomHours(0, 1), into: "i_key", text: "さびた箱が 新品に もどって、ふたが 開いた！"))
        c.setProp(TimeProp(id: "door", name: "扉", place: "p_final", looks: [
            TimeLook(from: 0, emoji: "🚪", text: "扉には カギが かかっている"),
        ], change: PropChange(hours: RoomHours(0, 3), item: "i_key", takes: true, text: "カチャッ！ 扉の カギが 開いた！", looks: [
            TimeLook(from: 0, emoji: "✨", text: "扉が 開いて、光が もれている"),
        ])))
        c.setQuestion("q_2", shownBy: "tablet")
        c.setQuestion("q_final", shownBy: "door")
        return c
    }

    private static let labels = ["q_1": "机の上", "q_2": "時計の下", "q_3": "ドアの横",
                                 "q_4": "本棚", "q_5": "まどのそば", "q_6": "いすの上"]

    private static func question(_ n: Int, _ title: String, _ text: String, _ answer: String, _ hints: [String]) -> Question {
        Question(id: "q_\(n)", title: title, prompt: Prompt(text: text), answers: [answer], hints: hints, place: "p_\(n)")
    }

    private static func question(_ n: Int, _ title: String, _ d: PuzzleDraft) -> Question {
        Question(id: "q_\(n)", title: title, prompt: Prompt(text: d.text, puzzle: d.puzzle), answers: [d.answer], hints: d.hints, place: "p_\(n)")
    }

    private static func paper(_ n: Int, _ title: String, _ recipe: PuzzleRecipe) -> Question {
        question(n, title, try! PuzzleMaker.make(recipe))  // 決まった中身なので失敗しない（テストで確かめる）
    }

    /// 「歌う石板」。答え「そら」は合言葉と大謎の計算に使うので、謎の一覧（PuzzleLibrary）を変えても変わらないよう、ここに持つ
    private static let stone: PuzzleDraft = {
        var d = try! PuzzleMaker.make(PuzzleRecipe(.rule, answer: "そら", examples: [PuzzleExample("1", "ど"), PuzzleExample("2", "れ"), PuzzleExample("3 3", "👂")], ask: "5 6"))
        d.text = "石板から メロディーが 聞こえる…"
        d.hints = ["1から順に 歌ってみよう", "ど れ み ふぁ そ ら し に、1から番号をつけよう"]
        return d
    }()

    private static let turn1 = Turn(
        id: "t_1", title: "ターン1",
        questions: [
            paper(1, "小問A", PuzzleRecipe(.pictures, answer: "たまご", seed: 2)),
            paper(2, "小問B", PuzzleRecipe(.rooms, answer: "かさ", seed: 1)),
            question(3, "小問C", stone),
        ],
        join: JoinRule([JoinPick(question: "q_1", index: 1), JoinPick(question: "q_2", index: 1), JoinPick(question: "q_3", index: 2)]),
        answers: ["たから"], onSolved: [.nextTurn])

    private static let turn2 = Turn(
        id: "t_2", title: "ターン2",
        questions: [
            paper(4, "小問D", PuzzleRecipe(.shift, answer: "ほし", seed: 1)),
            question(5, "小問E", "しょっぱい水が いっぱい。船がうかぶ 広い所は？", "うみ", ["夏に 泳ぎに行くよ", "う○"]),
            paper(6, "小問F", PuzzleRecipe(.maze, answer: "せんぷうき", seed: 1)),
        ],
        join: JoinRule([JoinPick(question: "q_4", index: 1), JoinPick(question: "q_5", index: 1),
                        JoinPick(question: "q_6", index: 1), JoinPick(question: "q_6", index: 5)]),
        answers: ["ほうせき"], onSolved: [.nextTurn])
}
