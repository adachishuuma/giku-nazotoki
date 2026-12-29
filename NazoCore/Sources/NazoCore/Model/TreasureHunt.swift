import Foundation

/// 宝さがしのもと。物語・謎・仕掛けがはじめから入っていて、作る人は部屋に置くだけで遊べる（中身は自由に直せる）。
public enum TreasureHunt: String, CaseIterable, Sendable {
    /// 小問 3 つ＋大謎
    case small
    /// 小問 6 つ＋大謎
    case large

    public func course(id: String) -> Course {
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
                           hints: ["地図の「こたえ」を見て、指で数えてみよう", self == .small ? "たまご（3）＋かさ（2）＋そら（2）" : "たから（3）＋ほうせき（4）"],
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
