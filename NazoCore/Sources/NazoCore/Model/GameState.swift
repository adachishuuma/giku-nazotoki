import Foundation

/// 仕掛けごとの記憶（回数・順番・集めた物など）
public struct MemoryState: Codable, Equatable, Sendable {
    public var count: Int = 0
    public var step: Int = 0
    public var collected: [String] = []
    /// slots：置き場所 ID → 置いたアイテム ID
    public var placed: [String: String] = [:]
    /// pattern：入力の並び（新しいものが後ろ）
    public var inputs: [String] = []
    /// hold：条件を満たし始めた時刻（経過秒）
    public var since: Double?

    public init() {}
}

/// いま表示している仮想の物（置き場所に何を出しているか）。途中保存から AR を元に戻すのに使う。
public struct VisibleEntry: Codable, Equatable, Sendable {
    public var action: Action
    public var progress: Double?
    /// この経過秒になったら消える（結果 showText の seconds。なしなら消えない）
    public var until: Double?

    public init(action: Action, progress: Double? = nil, until: Double? = nil) {
        self.action = action
        self.progress = progress
        self.until = until
    }
}

/// 遊んでいる間の状態（途中保存もする）。data-model.md。
/// opened と cleared は data-model.md の表に足したもの（大謎を開いたか・脱出したか）。
public struct GameState: Codable, Equatable, Sendable {
    /// 今のターン ID。最後のターンを越えたら nil（大謎の段階）
    public var currentTurn: String?
    /// 解けた小問・ターン・大謎の ID（解けた順）
    public var solved: [String]
    /// 持ち物（手に入れた順）
    public var inventory: [String]
    public var flags: [String: Bool]
    public var counters: [String: Int]
    public var memoryState: [String: MemoryState]
    /// 「1 回だけ」の仕掛けのうち、もう動いたもの
    public var fired: [String]
    public var visible: [VisibleEntry]
    /// openQuestion で開いた謎カード
    public var opened: [String]
    public var cleared: Bool
    public var hintsUsed: Int
    public var mistakes: Int
    /// 道具・アイテムを合わない所に使った回数（前の版の途中保存にはないので、なしも可）
    public var wrongUses: Int?
    /// まちがった使い方が多すぎて、ゲームオーバーになった
    public var gameOver: Bool?
    /// 時間のきっかけの始まり（経過秒）。謎カードをはじめて開いた時・ターンが始まった時・timer が前に動いた時（前の版の途中保存にはない）
    public var times: [String: Double]?
    /// じわじわ増えた手がかり（謎の ID → 文）
    public var clues: [String: [String]]?
    /// 部屋の今の時刻。まだ変えていなければ nil（コースの roomStart のまま）
    public var roomHour: Int?
    public var startedAt: Date?
    /// 撮った写真（撮った順。カメラ。前の版の途中保存にはないので、なしも可）
    public var photos: [PhotoRecord]?
    /// 今までに撮った枚数（写真 ID を付けるのに使う。消しても減らない）
    public var photoSerial: Int?
    /// 物 ID → 物の今の状態（M8。変わった物だけ入る。なければコースのはじめの状態）
    public var things: [String: ThingState]?
    /// 写真 ID → その写真に閉じ込めた物 ID（M8）
    public var captured: [String: [String]]?
    /// 物・置き場所 ID → 視線の記録（M8）
    public var gaze: [String: GazeState]?
    /// 最後に届いたスマホの位置と向き（M8）
    public var pose: PoseRecord?

    public init(
        currentTurn: String?, solved: [String] = [], inventory: [String] = [],
        flags: [String: Bool] = [:], counters: [String: Int] = [:],
        memoryState: [String: MemoryState] = [:], fired: [String] = [],
        visible: [VisibleEntry] = [], opened: [String] = [], cleared: Bool = false,
        hintsUsed: Int = 0, mistakes: Int = 0, startedAt: Date? = nil
    ) {
        self.currentTurn = currentTurn
        self.solved = solved
        self.inventory = inventory
        self.flags = flags
        self.counters = counters
        self.memoryState = memoryState
        self.fired = fired
        self.visible = visible
        self.opened = opened
        self.cleared = cleared
        self.hintsUsed = hintsUsed
        self.mistakes = mistakes
        self.startedAt = startedAt
    }

    /// コースの最初の状態
    public static func initial(for course: Course, startedAt: Date? = nil) -> GameState {
        GameState(
            currentTurn: course.turns.first?.id,
            flags: Dictionary(uniqueKeysWithValues: course.flags.map { ($0, false) }),
            counters: Dictionary(uniqueKeysWithValues: course.counters.map { ($0, 0) }),
            startedAt: startedAt
        )
    }

    public func isSolved(_ id: String) -> Bool { solved.contains(id) }
    /// カメラは、どのコースでもはじめから持っている（渡す仕掛けは要らない）
    public func has(_ item: String) -> Bool { item == cameraItemID || inventory.contains(item) }
    public func flag(_ name: String) -> Bool { flags[name] ?? false }
    public var allPhotos: [PhotoRecord] { photos ?? [] }
    public func photo(_ id: String) -> PhotoRecord? { photos?.first { $0.id == id } }

    /// 物の今の状態（変わっていなければコースのはじめの状態）
    public func thing(_ id: String, in course: Course) -> ThingState? {
        if let s = things?[id] { return s }
        return course.thing(id).map { ThingState(place: $0.place, behavior: $0.behavior) }
    }

    /// 物の今の位置
    public func thingPosition(_ id: String, in course: Course, at elapsed: Double) -> [Double]? {
        thing(id, in: course).flatMap { ThingMath.position($0, course: course, at: elapsed) }
    }

    /// フィルムの残り（なしなら無制限）
    public func filmLeft(in course: Course) -> Int? {
        course.camera?.film.map { max(0, $0 - (photoSerial ?? 0)) }
    }
}
