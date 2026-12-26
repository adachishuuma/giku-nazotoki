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
            c.places.append(Place(id: q.place!, label: Self.labels[q.id]!, mode: .surface))
        }
        c.places.append(Place(id: "p_final", label: "部屋のすみ", mode: .surface))
        // 仕掛けは全部の謎には付けない
        c.setReveal(Reveal(.look), for: "q_2")
        c.setReveal(Reveal(.rub), for: "q_3")
        if self == .large {
            c.setReveal(Reveal(.approach), for: "q_5")
            c.setReveal(Reveal(.chest), for: "q_6")
        }
        c.setReveal(Reveal(.keyChest, keyFrom: self == .small ? ["q_1", "q_3"] : ["q_3", "q_4", "q_6"]), for: "q_final")
        return c
    }

    private static let labels = ["q_1": "机の上", "q_2": "時計の下", "q_3": "ドアの横",
                                 "q_4": "本棚", "q_5": "まどのそば", "q_6": "いすの上"]

    private static func question(_ n: Int, _ title: String, _ text: String, _ answer: String, _ hints: [String]) -> Question {
        Question(id: "q_\(n)", title: title, prompt: Prompt(text: text), answers: [answer], hints: hints, place: "p_\(n)")
    }

    private static let turn1 = Turn(
        id: "t_1", title: "ターン1",
        questions: [
            question(1, "小問A", "わると、中から まるくて黄色いものが出てくる、白い食べものは？", "たまご", ["ニワトリがうむよ", "た○ご"]),
            question(2, "小問B", "雨の日に ひらいて、晴れの日は とじているものは？", "かさ", ["げんかんに あるかも", "か○"]),
            question(3, "小問C", "鳥や ひこうきが とぶ、上にひろがる 青いものは？", "そら", ["外に出て 上を見てみよう", "そ○"]),
        ],
        join: JoinRule([JoinPick(question: "q_1", index: 1), JoinPick(question: "q_2", index: 1), JoinPick(question: "q_3", index: 2)]),
        answers: ["たから"], onSolved: [.nextTurn])

    private static let turn2 = Turn(
        id: "t_2", title: "ターン2",
        questions: [
            question(4, "小問D", "夜の空で きらきら光る、小さなものは？", "ほし", ["昼間は 見えないよ", "ほ○"]),
            question(5, "小問E", "しょっぱい水が いっぱい。船がうかぶ 広い所は？", "うみ", ["夏に 泳ぎに行くよ", "う○"]),
            question(6, "小問F", "夏に、はねを くるくる回して 風をおくるものは？", "せんぷうき", ["電気で うごくよ", "せん○うき"]),
        ],
        join: JoinRule([JoinPick(question: "q_4", index: 1), JoinPick(question: "q_5", index: 1),
                        JoinPick(question: "q_6", index: 1), JoinPick(question: "q_6", index: 5)]),
        answers: ["ほうせき"], onSolved: [.nextTurn])
}
