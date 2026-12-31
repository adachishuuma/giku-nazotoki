import Foundation

/// 答えを先に決めたときの、おすすめ（作る画面で使う）
extension PuzzleMaker {
    /// おすすめする順（作り方が目で見て分かりやすいものから）。rule は、例を自分で書くので入れない
    private static let ideaOrder: [PuzzleKind] = [
        .pictures, .numbers, .shiritori, .leftover, .kanjiSum, .jukugo, .kanjiSplit, .sequences, .spiral,
        .arrows, .rooms, .flick, .shift, .address, .letter, .fraction, .missing, .tanuki, .maze, .chests,
        .dice, .clock, .zodiac, .strokes, .safe, .sudoku,
    ]

    /// この答えで、何も書き足さずに作れる紙の作り方。作れるものがなければ空
    public static func ideas(for answer: String) -> [PuzzleRecipe] {
        guard !answer.isBlank else { return [] }
        return ideaOrder.compactMap { kind in
            let sizes: [Int?] = kind == .sudoku ? Sudoku.sizes.map { $0 } : kind == .maze ? [6] : [nil]
            return sizes.lazy.map { PuzzleRecipe(kind, answer: answer, size: $0) }.first { (try? make($0)) != nil }
        }
    }

    /// この文字が入った、答えに使いやすいことば（短い順）
    public static func answerWords(containing letter: Character, limit: Int = 6) -> [(emoji: String, name: String)] {
        let hits = words.filter { $0.name.contains(letter) && !$0.name.contains("ー") }
        return Array(hits.enumerated().sorted { ($0.element.name.count, $0.offset) < ($1.element.name.count, $1.offset) }.map(\.element).prefix(limit))
    }
}
