import Foundation

/// コース：1 つの部屋の謎解き全体（data-model.md）。
public struct Course: Codable, Equatable, Sendable {
    public var version: Int
    public var id: String
    public var title: String
    public var story: String
    public var timeLimitSec: Int?
    public var places: [Place]
    public var items: [ItemDef]
    public var turns: [Turn]
    public var finale: Finale
    public var gimmicks: [Gimmick]
    public var flags: [String]
    public var counters: [String]
    /// 部屋に置く物（M8。なしも可）
    public var things: [Thing]?
    /// カメラの設定（M8。なしも可）
    public var camera: CameraSettings?
    /// あらかじめ撮った写真（M8。なしも可）
    public var presetPhotos: [PresetPhoto]?
    /// 部屋の時刻（0〜23 時）の始まり。nil なら、部屋の時刻は使わない（RoomTime.swift。前の版のコースにはない）
    public var roomStart: Int?
    /// 時刻で姿が変わる物（なしも可）
    public var props: [TimeProp]?
    /// 部屋の時間を、時刻ではなく時代で変えるときの年（例：-100・0・100）。nil なら時刻
    public var eras: [Int]?
    /// 時間を変えると別の物になる持ち物（なしも可）
    public var itemChanges: [ItemChange]?

    public init(
        version: Int = 1, id: String, title: String, story: String = "",
        timeLimitSec: Int? = nil, places: [Place] = [], items: [ItemDef] = [],
        turns: [Turn], finale: Finale, gimmicks: [Gimmick] = [],
        flags: [String] = [], counters: [String] = [],
        things: [Thing]? = nil, camera: CameraSettings? = nil, presetPhotos: [PresetPhoto]? = nil
    ) {
        self.things = things
        self.camera = camera
        self.presetPhotos = presetPhotos
        self.version = version
        self.id = id
        self.title = title
        self.story = story
        self.timeLimitSec = timeLimitSec
        self.places = places
        self.items = items
        self.turns = turns
        self.finale = finale
        self.gimmicks = gimmicks
        self.flags = flags
        self.counters = counters
    }
}

// MARK: - 置き場所

public enum PlaceMode: String, Codable, Sendable {
    /// 面に当てる
    case surface
    /// カメラの前方
    case forward
    /// スマホの位置
    case hand
}

/// 置き場所：部屋の中の位置。AR のアンカー（名前 "place:" + id）と結び付く。
public struct Place: Codable, Equatable, Sendable {
    public var id: String
    public var label: String
    public var mode: PlaceMode
    /// 4×4 の行列（列優先、16 個）
    public var transform: [Double]
    public var view: ViewRule?
    /// そろう絵（なしも可）。あれば transform が視点（スマホの位置と向き）になる
    public var align: AlignArt?

    public init(id: String, label: String, mode: PlaceMode, transform: [Double] = Place.identity, view: ViewRule? = nil,
                align: AlignArt? = nil) {
        self.id = id
        self.label = label
        self.mode = mode
        self.transform = transform
        self.view = view
        self.align = align
    }

    public static let identity: [Double] = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]

    /// 平行移動だけの行列（列優先）
    public static func translation(_ x: Double, _ y: Double, _ z: Double) -> [Double] {
        [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, z, 1]
    }
}

/// 見え方の条件：覗かないと見えない・この方向からだけ見える。
public struct ViewRule: Codable, Equatable, Sendable {
    public var maxDistance: Double?
    public var direction: [Double]?
    public var maxAngleDeg: Double?
    public var minHeight: Double?
    public var maxHeight: Double?

    public init(maxDistance: Double? = nil, direction: [Double]? = nil, maxAngleDeg: Double? = nil, minHeight: Double? = nil, maxHeight: Double? = nil) {
        self.maxDistance = maxDistance
        self.direction = direction
        self.maxAngleDeg = maxAngleDeg
        self.minHeight = minHeight
        self.maxHeight = maxHeight
    }
}

// MARK: - アイテム

public struct ItemDef: Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var icon: String
    public var model: String?
    /// メモに書いてある文（メモのアイテムだけ。持ち物で読める）
    public var text: String?
    /// 部屋に置いてある場所（メモのアイテムだけ。タップすると拾える）
    public var place: String?

    public init(id: String, name: String, icon: String, model: String? = nil, text: String? = nil, place: String? = nil) {
        self.id = id
        self.name = name
        self.icon = icon
        self.model = model
        self.text = text
        self.place = place
    }
}

// MARK: - ターン

public struct Turn: Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var questions: [Question]
    public var join: JoinRule
    public var answers: [String]
    public var onSolved: [Action]
    /// ヒントの言葉（なしも可）。先に決めて、i 番目の小問の答えから i 番目の文字を取り出すと、この言葉になる。
    /// これは答えではない。遊ぶ人はこの言葉をヒントにして解き（例：つなげろ → 空中ペンで光を結ぶ）、出てきた答え（answers）を打ち込む
    public var clue: String?
    /// ターンの問題用紙で、マス（解答用紙）の上に出す文（なしも可。上も下もなければアプリが決まった文を出す）。
    /// 例：ヒントの言葉が分かったあと「空中ペンで結んだ線の先に、何が浮かぶ？」
    public var prompt: String?
    /// マスの下に出す文（なしも可）。例：「現れた一文字を言え」
    public var promptBelow: String?
    /// 拡声器で叫んで答えるか（なければ、文字で答える）
    public var spoken: Bool?

    public init(id: String, title: String, questions: [Question], join: JoinRule, answers: [String], onSolved: [Action] = [],
                clue: String? = nil, prompt: String? = nil, promptBelow: String? = nil, spoken: Bool? = nil) {
        self.id = id
        self.title = title
        self.questions = questions
        self.join = join
        self.answers = answers
        self.onSolved = onSolved
        self.clue = clue
        self.prompt = prompt
        self.promptBelow = promptBelow
        self.spoken = spoken
    }

    /// 問題用紙の、マスの上と下に出す文
    public var sheetTexts: (above: String, below: String) {
        let above = prompt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let below = promptBelow?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !above.isEmpty || !below.isEmpty { return (above, below) }
        return ("解いた答えを マスに書こう。矢印の行を 横に読むと…？",
                clue == nil ? "" : "出てきた言葉の とおりにやってみよう。見つけた答えは…？")
    }
}

/// つなぎ方の 1 組：どの小問の答えの、何文字目か（1 始まり）。
public struct JoinPick: Codable, Equatable, Sendable {
    public var question: String
    public var index: Int

    public init(question: String, index: Int) {
        self.question = question
        self.index = index
    }
}

/// つなぎ方：組をつなぐ順に並べたもの。JSON では組の配列。
public struct JoinRule: Codable, Equatable, Sendable {
    public var picks: [JoinPick]

    public init(_ picks: [JoinPick]) {
        self.picks = picks
    }

    public init(from decoder: Decoder) throws {
        picks = try decoder.singleValueContainer().decode([JoinPick].self)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(picks)
    }
}

// MARK: - 小問

public enum QuestionKind: String, Codable, Sendable {
    /// 解く謎
    case solve
    /// 仕掛け
    case gimmick
}

/// 答えの種類。ことば（ひらがな）の答えは、文字を取り出してキーワードに使える。数字の答えはキーワードに使わない
public enum AnswerKind: String, Codable, Sendable, CaseIterable {
    /// ことば（ひらがな）
    case word
    /// 数字
    case number
}

/// 問題の中身：文、画像（任意）、絵文字（任意）、暗号の紙（任意）。
public struct Prompt: Codable, Equatable, Sendable {
    public var text: String
    public var image: String?
    public var emoji: String?
    /// 暗号の紙（任意）
    public var puzzle: Puzzle?

    public init(text: String, image: String? = nil, emoji: String? = nil, puzzle: Puzzle? = nil) {
        self.text = text
        self.image = image
        self.emoji = emoji
        self.puzzle = puzzle
    }
}

public struct Question: Codable, Equatable, Sendable {
    public var id: String
    public var kind: QuestionKind
    public var title: String
    public var prompt: Prompt
    /// 正解。最初が正式。
    public var answers: [String]
    public var hints: [String]
    public var place: String?
    public var appearsWhen: String?
    public var gimmick: String?
    /// 拡声器で叫んで答えるか（なければ、文字で答える）
    public var spoken: Bool?
    /// 答えの種類（なければ、ことば）
    public var answerKind: AnswerKind?

    public init(
        id: String, kind: QuestionKind = .solve, title: String, prompt: Prompt,
        answers: [String], hints: [String] = [], place: String? = nil,
        appearsWhen: String? = nil, gimmick: String? = nil, spoken: Bool? = nil, answerKind: AnswerKind? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.prompt = prompt
        self.answers = answers
        self.hints = hints
        self.place = place
        self.appearsWhen = appearsWhen
        self.gimmick = gimmick
        self.spoken = spoken
        self.answerKind = answerKind
    }

    /// 答えの種類（なければ、ことば）
    public var effectiveAnswerKind: AnswerKind { answerKind ?? .word }
}

// MARK: - 大謎

/// 大謎：小問カードと同じ項目に、uses と onSolved を足したもの。
public struct Finale: Codable, Equatable, Sendable {
    public var id: String
    public var kind: QuestionKind
    public var title: String
    public var prompt: Prompt
    public var answers: [String]
    public var hints: [String]
    public var place: String?
    public var appearsWhen: String?
    public var gimmick: String?
    /// 拡声器で叫んで答えるか（なければ、文字で答える）
    public var spoken: Bool?
    /// 伏線として使うもの（置き場所・小問・アイテムの ID）
    public var uses: [String]
    public var onSolved: [Action]
    /// 答えの種類（なければ、ことば）
    public var answerKind: AnswerKind?

    public init(
        id: String, kind: QuestionKind = .solve, title: String, prompt: Prompt,
        answers: [String], hints: [String] = [], place: String? = nil,
        appearsWhen: String? = nil, gimmick: String? = nil,
        uses: [String] = [], onSolved: [Action] = [.clear], spoken: Bool? = nil, answerKind: AnswerKind? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.prompt = prompt
        self.answers = answers
        self.hints = hints
        self.place = place
        self.appearsWhen = appearsWhen
        self.gimmick = gimmick
        self.uses = uses
        self.onSolved = onSolved
        self.spoken = spoken
        self.answerKind = answerKind
    }

    /// 謎カードとして見せるための小問の形
    public var asQuestion: Question {
        Question(id: id, kind: kind, title: title, prompt: prompt, answers: answers,
                 hints: hints, place: place, appearsWhen: appearsWhen, gimmick: gimmick, spoken: spoken, answerKind: answerKind)
    }
}

// MARK: - 探す

extension Course {
    public func place(_ id: String) -> Place? { places.first { $0.id == id } }
    public func item(_ id: String) -> ItemDef? { items.first { $0.id == id } }
    public func thing(_ id: String) -> Thing? { things?.first { $0.id == id } }
    public var allThings: [Thing] { things ?? [] }
    public func presetPhoto(_ id: String) -> PresetPhoto? { presetPhotos?.first { $0.id == id } }
    /// 写る距離の上限（m）
    public var photoDistance: Double { camera?.photoDistance ?? PhotoMath.maxDistance }
    public func turn(_ id: String) -> Turn? { turns.first { $0.id == id } }
    public func gimmick(_ id: String) -> Gimmick? { gimmicks.first { $0.id == id } }

    /// 小問（大謎を含む）を ID で探す
    public func question(_ id: String) -> Question? {
        for t in turns {
            if let q = t.questions.first(where: { $0.id == id }) { return q }
        }
        return finale.id == id ? finale.asQuestion : nil
    }

    /// 小問が入っているターン
    public func turn(containing questionID: String) -> Turn? {
        turns.first { $0.questions.contains { $0.id == questionID } }
    }
}
