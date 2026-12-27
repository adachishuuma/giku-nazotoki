import Foundation

/// 暗号の紙：問題カードに描く図。画面は blocks を上から描くだけなので、謎の種類が増えても画面のコードは増えない。
public struct Puzzle: Codable, Equatable, Sendable {
    /// 作り方（作る画面で直すとき・答えとのずれを調べるときに使う）
    public var recipe: PuzzleRecipe
    /// 描く中身
    public var blocks: [PuzzleBlock]

    public init(recipe: PuzzleRecipe, blocks: [PuzzleBlock]) {
        self.recipe = recipe
        self.blocks = blocks
    }
}

/// 図の 1 かたまり：文か、ます目。
public struct PuzzleBlock: Codable, Equatable, Sendable {
    public enum Style: String, Codable, Sendable {
        /// 全部のますに細い線
        case table
        /// 線なし（edges の線だけ引く）
        case plain
        /// ますの間をあけて並べる
        case tiles
    }

    public var text: String?
    public var rows: [[PuzzleCell]]?
    public var style: Style?
    /// 太い線で区切る大きさ（数独）
    public var boxRows: Int?
    public var boxCols: Int?
    /// 遊ぶ人がさわれるます：1 以上なら空いたますに 1〜この数を入れられる（数独）。0 ならタップで色を付けられる（迷路）
    public var input: Int?

    public init(text: String) { self.text = text }

    public init(rows: [[PuzzleCell]], style: Style, boxRows: Int? = nil, boxCols: Int? = nil, input: Int? = nil) {
        self.rows = rows
        self.style = style
        self.boxRows = boxRows
        self.boxCols = boxCols
        self.input = input
    }
}

public struct PuzzleCell: Codable, Equatable, Sendable {
    public var text: String?
    /// すみの小さな印（①など）
    public var mark: String?
    /// 色を付けて目立たせる
    public var tint: Bool?
    /// 太い線を引く辺：t 上・r 右・b 下・l 左
    public var edges: String?

    public init(_ text: String? = nil, mark: String? = nil, tint: Bool? = nil, edges: String? = nil) {
        self.text = text
        self.mark = mark
        self.tint = tint
        self.edges = edges
    }
}

public enum PuzzleKind: String, Codable, CaseIterable, Sendable {
    /// 絵の名前の、色のついたますを読む
    case pictures
    /// 五十音をずらす
    case shift
    /// 五十音表の番地
    case address
    /// 部屋の形の記号
    case rooms
    /// 矢印の通りに進む
    case arrows
    /// 迷路の道で拾う
    case maze
    /// たぬき（た を抜く）
    case tanuki
    /// 数独
    case sudoku
    /// うずまきに読む（ask になぞなぞの文を入れられる）
    case spiral
    /// 同じ番号には同じ文字
    case numbers
    /// 絵をしりとりの順にならべる
    case shiritori
    /// 絵の名前を消して、のこりを読む
    case leftover
    /// フリック入力のキーと向き
    case flick
    /// アルファベットの何番目か（ローマ字）
    case fraction
    /// 五十音の行から、いない文字を読む
    case missing
    /// ほんとうが 1 つだけの宝箱
    case chests
    /// まわりの漢字と熟語になる、まんなかの漢字（ask に漢字、examples にまわりの漢字）
    case jukugo
    /// 漢字のたし算・ひき算（ask に式）
    case kanjiSum
    /// 漢字をカタカナにわける（ask に漢字）
    case kanjiSplit
    /// 順番のあるものの、きえた文字
    case sequences
    /// 「て が み」の読みかえ（ask になぞなぞの文）
    case letter
    /// サイコロのうらの数（数字の答え）
    case dice
    /// 時計のたし算（数字の答え）
    case clock
    /// えとの順番（数字の答え）
    case zodiac
    /// 画数（数字の答え）
    case strokes
    /// ◎と○で 3 けたを当てる（数字の答え）
    case safe
    /// 例からルールを見つける（自分で作る）
    case rule

    /// 答えによっては、作る人が漢字や文を書き足す種類
    public var mayNeedInput: Bool { [.jukugo, .kanjiSum, .kanjiSplit, .letter].contains(self) }

    /// 答えが数字だけの種類
    public var isNumeric: Bool { [.dice, .clock, .zodiac, .strokes, .safe].contains(self) }
}

/// 紙の作り方。同じ作り方からは、いつも同じ紙ができる。
public struct PuzzleRecipe: Codable, Equatable, Sendable {
    public var kind: PuzzleKind
    public var answer: String
    public var seed: Int
    /// 数独（4・6・9）と迷路（6・7・8）の大きさ
    public var size: Int?
    /// 数独：最初から数字を見せるます（左上から 0, 1, 2…）。なければアプリが選ぶ
    public var open: [Int]?
    /// rule の例（左 → 右）
    public var examples: [PuzzleExample]?
    /// rule で最後に聞くこと。spiral では、うずまきに書くなぞなぞの文（なければ「こたえは○○」）
    public var ask: String?

    public init(_ kind: PuzzleKind, answer: String, seed: Int = 1, size: Int? = nil, open: [Int]? = nil,
                examples: [PuzzleExample]? = nil, ask: String? = nil) {
        self.kind = kind
        self.answer = answer
        self.seed = seed
        self.size = size
        self.open = open
        self.examples = examples
        self.ask = ask
    }
}

public struct PuzzleExample: Codable, Equatable, Sendable {
    public var left: String
    public var right: String

    public init(_ left: String, _ right: String) {
        self.left = left
        self.right = right
    }
}

/// 作れないわけ（そのまま画面に出せることば）
public struct PuzzleError: Error, Equatable, Sendable {
    public var message: String
    init(_ message: String) { self.message = message }
}

/// できた謎：紙・問題の文・ヒント
public struct PuzzleDraft: Equatable, Sendable {
    public var puzzle: Puzzle
    public var text: String
    public var hints: [String]

    public init(puzzle: Puzzle, text: String, hints: [String]) {
        self.puzzle = puzzle
        self.text = text
        self.hints = hints
    }

    public var answer: String { puzzle.recipe.answer }
}

extension Puzzle {
    /// 紙の答えが、正解に入っているか（正解だけ直すと、紙とずれる）
    public func matches(_ answers: [String]) -> Bool {
        Answers.isCorrect(recipe.answer, answers: answers)
    }
}

/// いつも同じ順に出る乱数（端末や OS が変わっても同じ紙になるように、並べ替えも自前）
struct PuzzleRandom {
    private var state: UInt64
    init(_ seed: Int) { state = UInt64(bitPattern: Int64(seed)) }

    mutating func next(_ n: Int) -> Int {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Int((z ^ (z >> 31)) % UInt64(n))
    }

    mutating func shuffled<T>(_ list: [T]) -> [T] {
        var a = list
        for i in stride(from: a.count - 1, to: 0, by: -1) { a.swapAt(i, next(i + 1)) }
        return a
    }
}
