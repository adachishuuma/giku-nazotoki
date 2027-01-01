import Foundation

/// 遊び方の練習のコース。仮想の部屋（カメラを使わない 3D の部屋）で遊ぶ。
/// 流れ：光を探して小問 3 つを解く → 問題用紙で「つなげ」→ 空中ペンで光を 1→2→3 と結ぶと V の形 → ターンの答え V → 大謎 → 脱出。
/// 置き場所の位置は、仮想の部屋の中の位置（m）。部屋に入ったときの目の高さ 1.3m・部屋のまん中が原点。
extension Course {
    public static let playTutorialID = "tutorial-play"

    /// 練習の小問の答え（つ・な・げ が 1 文字ずつ入る）
    static let tutorialWords = ["つくえ", "さかな", "かげ"]

    public static func playTutorial() -> Course {
        let prompts = ["勉強するときに 使う台は？（ひらがな 3 文字）",
                       "海や川を 泳ぐ 生き物は？（ひらがな 3 文字）",
                       "光が当たると 足元にできる 黒いものは？（ひらがな 2 文字）"]
        let hints = ["机（つ○○）", "魚のこと", "かげ"]
        // 部屋の奥の壁ぞいに、入口から見ると V の形に並ぶ（本棚の上 → 机の上 → 額）
        let spots: [(String, String, [Float])] = [
            ("p_1", "本棚の上", [-0.75, 1.85, -1.75]),
            ("p_2", "机の上", [0, 0.8, -1.55]),
            ("p_3", "壁の額", [0.75, 1.85, -1.98]),
            ("p_final", "部屋のまん中", [0, 1.3, -1.1]),
        ]
        let places = spots.map { Place(id: $0.0, label: $0.1, mode: .surface, transform: Self.translation($0.2)) }
        let qs = (0..<3).map { i in
            Question(id: "q_\(i + 1)", title: "小問\(i + 1)", prompt: Prompt(text: prompts[i]),
                     answers: [tutorialWords[i]], hints: [hints[i]], place: "p_\(i + 1)")
        }
        var c = Course(
            id: playTutorialID, title: "練習：はじめての脱出",
            story: "遊び方の練習。部屋の中の光を探して、謎を解いて脱出しよう。",
            timeLimitSec: 900, places: places,
            turns: [Turn(id: "t_1", title: "ターン1", questions: qs, join: JoinRule([]), answers: [], onSolved: [.nextTurn])],
            finale: Finale(id: "q_final", title: "大謎", prompt: Prompt(text: "V の字の いちばん下の 光が あった 家具は？（ひらがな 3 文字）"),
                           answers: ["つくえ", "机"], hints: ["V の下の光は、2 番目に解いた謎の所"],
                           place: "p_final", uses: [], onSolved: [.clear])
        )
        _ = c.setTurnWord("t_1", "つなげ")
        c.fitJoinPicks()
        c.turns[0].answers = ["V", "ブイ"]
        c.turns[0].promptBelow = "出てきた言葉の とおりに、空中ペンで 光を 1→2→3 の順に 結ぼう。浮かんだ アルファベットは？"
        c.setTrail(Trail(order: ["q_1", "q_2", "q_3"], pen: true, afterTurn: "t_1"))
        return c
    }

    /// 位置だけの変換（列ごとに並べた 4×4）
    static func translation(_ p: [Float]) -> [Double] {
        [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, Double(p[0]), Double(p[1]), Double(p[2]), 1]
    }
}
