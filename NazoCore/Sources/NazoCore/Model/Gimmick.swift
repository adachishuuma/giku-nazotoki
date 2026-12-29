import Foundation

/// 仕掛け：もし（conditions）・いつ（trigger）・どうなる（actions）＋記憶（memory）。rule-engine.md。
public struct Gimmick: Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var trigger: Trigger
    public var conditions: [Condition]
    public var memory: Memory?
    public var actions: [Action]
    public var `repeat`: Repeat
    /// 遊ぶ人への、なぞめいたことば。仕掛けが動くまで地図に出し、場所には小さな吹き出しを出す（なしなら吹き出しも出さない）
    public var guide: String?
    /// どうすればよいかのヒント。遊ぶ人がヒントを開いたときだけ見せる
    public var hint: String?

    public init(id: String, title: String, trigger: Trigger, conditions: [Condition] = [],
                memory: Memory? = nil, actions: [Action], repeat: Repeat = .once, guide: String? = nil, hint: String? = nil) {
        self.id = id
        self.title = title
        self.trigger = trigger
        self.conditions = conditions
        self.memory = memory
        self.actions = actions
        self.repeat = `repeat`
        self.guide = guide
        self.hint = hint
    }

    enum CodingKeys: String, CodingKey {
        case id, title, trigger, conditions, memory, actions, `repeat`, guide, hint
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        trigger = try c.decode(Trigger.self, forKey: .trigger)
        conditions = try c.decodeIfPresent([Condition].self, forKey: .conditions) ?? []
        memory = try c.decodeIfPresent(Memory.self, forKey: .memory)
        actions = try c.decode([Action].self, forKey: .actions)
        `repeat` = try c.decodeIfPresent(Repeat.self, forKey: .repeat) ?? .once
        guide = try c.decodeIfPresent(String.self, forKey: .guide)
        hint = try c.decodeIfPresent(String.self, forKey: .hint)
    }
}

/// 1 回だけか、何度でもか
public enum Repeat: String, Codable, Sendable {
    case once
    case always
}

public enum TiltDirection: String, Codable, Sendable {
    case forward, back, left, right, faceDown
}

/// 解けた対象：小問（大謎を含む）かターン。JSON では "question" か "turn" のどちらかの項目。
public enum SolvedTarget: Equatable, Sendable {
    case question(String)
    case turn(String)

    public var id: String {
        switch self {
        case .question(let id), .turn(let id): id
        }
    }
}

public enum CompareOp: String, Codable, Sendable {
    case eq, ne, lt, le, gt, ge

    public func compare(_ a: Double, _ b: Double) -> Bool {
        switch self {
        case .eq: a == b
        case .ne: a != b
        case .lt: a < b
        case .le: a <= b
        case .gt: a > b
        case .ge: a >= b
        }
    }
}

// MARK: - きっかけ

public enum Trigger: Equatable, Sendable {
    case start
    case tap(target: String)
    case lookAt(target: String, seconds: Double)
    case approach(target: String, distance: Double)
    case peek(target: String)
    case rub(target: String, count: Int)
    case pinch(target: String)
    case trace(target: String, shape: String)
    case shake
    case tilt(direction: TiltDirection)
    /// 拡声器を持って、言葉のどれかを声に出した
    case speak(words: [String])
    /// photos：写真の条件の列（1 つ＝絞り込みに合う写真 1 枚。["p1"] と書けば p1 が写っている写真）
    case combine(items: [String], ordered: Bool, photos: [PhotoFilter] = [])
    /// photo があれば、item の代わりに、その絞り込みに合う写真を使ったとき（M8）
    case use(item: String, target: String, photo: PhotoFilter? = nil)
    /// カメラで撮った。targets が空でなければ、それが全部写っていたときだけ。filter で絞り込める（M8）
    case photo(targets: [String], filter: PhotoFilter? = nil)
    /// 写真の一覧で写真を開いた。zoomed なら拡大したとき（M8）
    case photoOpened(filter: PhotoFilter?, zoomed: Bool)
    /// 物・置き場所を見た瞬間（M8）
    case gazeStart(target: String)
    /// 目をそらした瞬間（M8）
    case gazeEnd(target: String)
    /// seconds 秒見ていない（見るとまた数え直す。M8）
    case unwatched(target: String, seconds: Double)
    /// そろう絵（art の置き場所）がそろった
    case aligned(art: String)
    /// correct が nil なら正誤どちらでも合う
    case answer(question: String, correct: Bool?)
    case solved(SolvedTarget)
    case itemGot(item: String)
    case flagSet(flag: String)
    /// from から seconds 秒たった。★仮：from が謎なら、そのカードをはじめて開いた時から。ターンなら、始まった時から。なしなら遊び始めから
    case timer(seconds: Double, from: String?)
    /// 道具の時計を target に使い、start 時から hours 時間進めた。scene は時間で変わる物（見た目だけ）
    case setClock(target: String, start: Int, hours: Int, scene: ClockScene)
    /// 部屋の時刻を、この範囲に合わせた
    case roomTime(RoomHours)

    public var kind: String {
        switch self {
        case .start: "start"
        case .tap: "tap"
        case .lookAt: "lookAt"
        case .approach: "approach"
        case .peek: "peek"
        case .rub: "rub"
        case .pinch: "pinch"
        case .trace: "trace"
        case .shake: "shake"
        case .tilt: "tilt"
        case .combine: "combine"
        case .use: "use"
        case .speak: "speak"
        case .photo: "photo"
        case .photoOpened: "photoOpened"
        case .gazeStart: "gazeStart"
        case .gazeEnd: "gazeEnd"
        case .unwatched: "unwatched"
        case .aligned: "aligned"
        case .answer: "answer"
        case .solved: "solved"
        case .itemGot: "itemGot"
        case .flagSet: "flagSet"
        case .timer: "timer"
        case .setClock: "setClock"
        case .roomTime: "roomTime"
        }
    }

    /// 写真の絞り込み（photo・photoOpened・use の写真。M8）
    public var photoFilter: PhotoFilter? {
        switch self {
        case .photo(let t, let f): (f ?? PhotoFilter.any).adding(shows: t)
        case .photoOpened(let f, _): f ?? PhotoFilter.any
        case .use(_, _, let f): f
        default: nil
        }
    }

    /// 対象の置き場所（ない部品は nil）
    public var target: String? {
        switch self {
        case .tap(let t), .lookAt(let t, _), .approach(let t, _), .peek(let t),
             .rub(let t, _), .pinch(let t), .trace(let t, _), .use(_, let t, _), .setClock(let t, _, _, _),
             .gazeStart(let t), .gazeEnd(let t), .unwatched(let t, _):
            t
        default:
            nil
        }
    }
}

extension Trigger: Codable {
    enum K: String, CodingKey {
        case kind, target, seconds, distance, to, count, shape, direction, items, ordered, photos, targets, art
        case item, question, correct, turn, flag, from, filter, photo, zoomed, words, start, hours, scene
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        let kind = try c.decode(String.self, forKey: .kind)
        func s(_ k: K) throws -> String { try c.decode(String.self, forKey: k) }
        func d(_ k: K) throws -> Double { try c.decode(Double.self, forKey: k) }
        switch kind {
        case "start": self = .start
        case "tap": self = .tap(target: try s(.target))
        case "lookAt": self = .lookAt(target: try s(.target), seconds: try d(.seconds))
        case "approach": self = .approach(target: try s(.target), distance: try d(.distance))
        case "peek": self = .peek(target: try s(.target))
        case "rub": self = .rub(target: try s(.target), count: try c.decodeIfPresent(Int.self, forKey: .count) ?? 1)
        case "pinch": self = .pinch(target: try s(.target))
        case "trace": self = .trace(target: try s(.target), shape: try s(.shape))
        case "shake": self = .shake
        case "tilt": self = .tilt(direction: try c.decode(TiltDirection.self, forKey: .direction))
        case "combine":
            self = .combine(items: try c.decodeIfPresent([String].self, forKey: .items) ?? [],
                            ordered: try c.decodeIfPresent(Bool.self, forKey: .ordered) ?? false,
                            photos: try c.decodeIfPresent([PhotoFilter].self, forKey: .photos) ?? [])
        case "use":
            let photo = try c.decodeIfPresent(PhotoFilter.self, forKey: .photo)
            self = .use(item: try c.decodeIfPresent(String.self, forKey: .item) ?? "", target: try s(.target), photo: photo)
        case "photo":
            self = .photo(targets: try c.decodeIfPresent([String].self, forKey: .targets) ?? [],
                          filter: try c.decodeIfPresent(PhotoFilter.self, forKey: .filter))
        case "photoOpened":
            self = .photoOpened(filter: try c.decodeIfPresent(PhotoFilter.self, forKey: .filter),
                                zoomed: try c.decodeIfPresent(Bool.self, forKey: .zoomed) ?? false)
        case "gazeStart": self = .gazeStart(target: try s(.target))
        case "gazeEnd": self = .gazeEnd(target: try s(.target))
        case "unwatched": self = .unwatched(target: try s(.target), seconds: try d(.seconds))
        case "aligned": self = .aligned(art: try s(.art))
        case "speak": self = .speak(words: try c.decode([String].self, forKey: .words))
        case "answer":
            self = .answer(question: try s(.question), correct: try c.decodeIfPresent(Bool.self, forKey: .correct))
        case "solved":
            if let q = try c.decodeIfPresent(String.self, forKey: .question) {
                self = .solved(.question(q))
            } else {
                self = .solved(.turn(try s(.turn)))
            }
        case "itemGot": self = .itemGot(item: try s(.item))
        case "flagSet": self = .flagSet(flag: try s(.flag))
        case "timer": self = .timer(seconds: try d(.seconds), from: try c.decodeIfPresent(String.self, forKey: .from))
        case "setClock":
            self = .setClock(target: try s(.target), start: try c.decode(Int.self, forKey: .start), hours: try c.decode(Int.self, forKey: .hours),
                             scene: try c.decodeIfPresent(ClockScene.self, forKey: .scene) ?? .ice)
        case "roomTime": self = .roomTime(RoomHours(try c.decode(Int.self, forKey: .from), try c.decode(Int.self, forKey: .to)))
        default:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "知らないきっかけ: \(kind)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        try c.encode(kind, forKey: .kind)
        switch self {
        case .start, .shake: break
        case .tap(let t), .peek(let t), .pinch(let t), .gazeStart(let t), .gazeEnd(let t):
            try c.encode(t, forKey: .target)
        case .unwatched(let t, let sec):
            try c.encode(t, forKey: .target)
            try c.encode(sec, forKey: .seconds)
        case .photoOpened(let f, let zoomed):
            try c.encodeIfPresent(f, forKey: .filter)
            if zoomed { try c.encode(zoomed, forKey: .zoomed) }
        case .lookAt(let t, let sec):
            try c.encode(t, forKey: .target)
            try c.encode(sec, forKey: .seconds)
        case .approach(let t, let dist):
            try c.encode(t, forKey: .target)
            try c.encode(dist, forKey: .distance)
        case .rub(let t, let n):
            try c.encode(t, forKey: .target)
            try c.encode(n, forKey: .count)
        case .trace(let t, let shape):
            try c.encode(t, forKey: .target)
            try c.encode(shape, forKey: .shape)
        case .tilt(let dir):
            try c.encode(dir, forKey: .direction)
        case .combine(let items, let ordered, let photos):
            try c.encode(items, forKey: .items)
            try c.encode(ordered, forKey: .ordered)
            if !photos.isEmpty { try c.encode(photos, forKey: .photos) }
        case .photo(let targets, let f):
            if !targets.isEmpty { try c.encode(targets, forKey: .targets) }
            if let f, !f.isEmpty { try c.encode(f, forKey: .filter) }
        case .aligned(let art):
            try c.encode(art, forKey: .art)
        case .use(let item, let t, let photo):
            if !item.isEmpty || photo == nil { try c.encode(item, forKey: .item) }
            try c.encode(t, forKey: .target)
            try c.encodeIfPresent(photo, forKey: .photo)
        case .speak(let words):
            try c.encode(words, forKey: .words)
        case .answer(let q, let correct):
            try c.encode(q, forKey: .question)
            try c.encodeIfPresent(correct, forKey: .correct)
        case .solved(.question(let q)):
            try c.encode(q, forKey: .question)
        case .solved(.turn(let t)):
            try c.encode(t, forKey: .turn)
        case .itemGot(let item):
            try c.encode(item, forKey: .item)
        case .flagSet(let flag):
            try c.encode(flag, forKey: .flag)
        case .timer(let sec, let from):
            try c.encode(sec, forKey: .seconds)
            try c.encodeIfPresent(from, forKey: .from)
        case .setClock(let t, let start, let hours, let scene):
            try c.encode(t, forKey: .target)
            try c.encode(start, forKey: .start)
            try c.encode(hours, forKey: .hours)
            try c.encode(scene, forKey: .scene)
        case .roomTime(let r):
            try c.encode(r.from, forKey: .from)
            try c.encode(r.to, forKey: .to)
        }
    }
}

// MARK: - 条件

public indirect enum Condition: Equatable, Sendable {
    case has(item: String)
    case notHas(item: String)
    case flag(flag: String, value: Bool)
    case counter(counter: String, op: CompareOp, value: Int)
    case solved(SolvedTarget)
    case lookingAt(target: String)
    case near(target: String, distance: Double)
    case phoneHeight(min: Double?, max: Double?)
    case inTurn(turn: String)
    case elapsed(op: CompareOp, seconds: Double)
    /// その置き場所・アイテムが全部写った写真を持っている。filter で絞り込める（M8）
    case hasPhoto(targets: [String], filter: PhotoFilter? = nil)
    /// 今その物・置き場所を見ている（画面の中央。M8）
    case looking(target: String)
    /// 今その物・置き場所が視界の外にある（M8）
    case outOfView(target: String)
    /// 今その物・置き場所の方向を向いている（ずれ angle 以内。なしなら ★30°。M8）
    case facing(target: String, angle: Double?)
    /// 遊ぶ人が画面を見ている（★機種による。分からなければ満たさない。M8）
    case watchingScreen(value: Bool)
    /// 今のできごとが撮ったことで、その写真がそろう絵（art）の視点から撮られた。distance・angle がなければそろう絵の値
    case fromViewpoint(art: String, distance: Double?, angle: Double?)
    /// 部屋の時刻が、この範囲の間
    case roomTime(RoomHours)
    case anyOf([Condition])
    case not(Condition)

    public var kind: String {
        switch self {
        case .has: "has"
        case .notHas: "notHas"
        case .flag: "flag"
        case .counter: "counter"
        case .solved: "solved"
        case .lookingAt: "lookingAt"
        case .near: "near"
        case .phoneHeight: "phoneHeight"
        case .inTurn: "inTurn"
        case .elapsed: "elapsed"
        case .hasPhoto: "hasPhoto"
        case .looking: "looking"
        case .outOfView: "outOfView"
        case .facing: "facing"
        case .watchingScreen: "watchingScreen"
        case .fromViewpoint: "fromViewpoint"
        case .roomTime: "roomTime"
        case .anyOf: "anyOf"
        case .not: "not"
        }
    }
}

extension Condition: Codable {
    enum K: String, CodingKey {
        case kind, item, flag, value, counter, op, question, turn, target, distance, min, max, seconds
        case conditions, condition, targets, art, angle, filter, from, to
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        let kind = try c.decode(String.self, forKey: .kind)
        func s(_ k: K) throws -> String { try c.decode(String.self, forKey: k) }
        switch kind {
        case "has": self = .has(item: try s(.item))
        case "notHas": self = .notHas(item: try s(.item))
        case "flag": self = .flag(flag: try s(.flag), value: try c.decodeIfPresent(Bool.self, forKey: .value) ?? true)
        case "counter":
            self = .counter(counter: try s(.counter), op: try c.decode(CompareOp.self, forKey: .op),
                            value: try c.decode(Int.self, forKey: .value))
        case "solved":
            if let q = try c.decodeIfPresent(String.self, forKey: .question) {
                self = .solved(.question(q))
            } else {
                self = .solved(.turn(try s(.turn)))
            }
        case "lookingAt": self = .lookingAt(target: try s(.target))
        case "near": self = .near(target: try s(.target), distance: try c.decode(Double.self, forKey: .distance))
        case "phoneHeight":
            self = .phoneHeight(min: try c.decodeIfPresent(Double.self, forKey: .min),
                                max: try c.decodeIfPresent(Double.self, forKey: .max))
        case "inTurn": self = .inTurn(turn: try s(.turn))
        case "elapsed":
            self = .elapsed(op: try c.decode(CompareOp.self, forKey: .op), seconds: try c.decode(Double.self, forKey: .seconds))
        case "hasPhoto":
            self = .hasPhoto(targets: try c.decodeIfPresent([String].self, forKey: .targets) ?? [],
                             filter: try c.decodeIfPresent(PhotoFilter.self, forKey: .filter))
        case "looking": self = .looking(target: try s(.target))
        case "outOfView": self = .outOfView(target: try s(.target))
        case "facing": self = .facing(target: try s(.target), angle: try c.decodeIfPresent(Double.self, forKey: .angle))
        case "watchingScreen": self = .watchingScreen(value: try c.decodeIfPresent(Bool.self, forKey: .value) ?? true)
        case "fromViewpoint":
            self = .fromViewpoint(art: try s(.art), distance: try c.decodeIfPresent(Double.self, forKey: .distance),
                                  angle: try c.decodeIfPresent(Double.self, forKey: .angle))
        // なくした部品「くり返す 1 日の時間帯」。前に作ったコースが読めなくならないように、いつでも満たす条件にする
        case "dayPhase": self = .not(.anyOf([]))
        case "roomTime": self = .roomTime(RoomHours(try c.decode(Int.self, forKey: .from), try c.decode(Int.self, forKey: .to)))
        case "anyOf": self = .anyOf(try c.decode([Condition].self, forKey: .conditions))
        case "not": self = .not(try c.decode(Condition.self, forKey: .condition))
        default:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "知らない条件: \(kind)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        try c.encode(kind, forKey: .kind)
        switch self {
        case .has(let item), .notHas(let item):
            try c.encode(item, forKey: .item)
        case .flag(let flag, let value):
            try c.encode(flag, forKey: .flag)
            try c.encode(value, forKey: .value)
        case .counter(let counter, let op, let value):
            try c.encode(counter, forKey: .counter)
            try c.encode(op, forKey: .op)
            try c.encode(value, forKey: .value)
        case .solved(.question(let q)):
            try c.encode(q, forKey: .question)
        case .solved(.turn(let t)):
            try c.encode(t, forKey: .turn)
        case .lookingAt(let t):
            try c.encode(t, forKey: .target)
        case .near(let t, let dist):
            try c.encode(t, forKey: .target)
            try c.encode(dist, forKey: .distance)
        case .phoneHeight(let lo, let hi):
            try c.encodeIfPresent(lo, forKey: .min)
            try c.encodeIfPresent(hi, forKey: .max)
        case .inTurn(let t):
            try c.encode(t, forKey: .turn)
        case .elapsed(let op, let sec):
            try c.encode(op, forKey: .op)
            try c.encode(sec, forKey: .seconds)
        case .hasPhoto(let targets, let f):
            try c.encode(targets, forKey: .targets)
            if let f, !f.isEmpty { try c.encode(f, forKey: .filter) }
        case .looking(let t), .outOfView(let t):
            try c.encode(t, forKey: .target)
        case .facing(let t, let angle):
            try c.encode(t, forKey: .target)
            try c.encodeIfPresent(angle, forKey: .angle)
        case .watchingScreen(let v):
            try c.encode(v, forKey: .value)
        case .fromViewpoint(let art, let dist, let angle):
            try c.encode(art, forKey: .art)
            try c.encodeIfPresent(dist, forKey: .distance)
            try c.encodeIfPresent(angle, forKey: .angle)
        case .roomTime(let r):
            try c.encode(r.from, forKey: .from)
            try c.encode(r.to, forKey: .to)
        case .anyOf(let list):
            try c.encode(list, forKey: .conditions)
        case .not(let cond):
            try c.encode(cond, forKey: .condition)
        }
    }
}

// MARK: - 記憶

public enum Memory: Equatable, Sendable {
    case count(n: Int)
    case sequence(steps: [Trigger], resetOnMiss: Bool)
    case hold(seconds: Double)
    case collect(targets: [String])
    /// 置き場所 ID → アイテム ID
    case slots([String: String])
    case pattern([String])
    /// ★未決：何と比べるかが決まっていないので、エンジンではまだ動かさない
    case random(choices: [String])

    public var kind: String {
        switch self {
        case .count: "count"
        case .sequence: "sequence"
        case .hold: "hold"
        case .collect: "collect"
        case .slots: "slots"
        case .pattern: "pattern"
        case .random: "random"
        }
    }
}

extension Memory: Codable {
    enum K: String, CodingKey {
        case kind, n, steps, resetOnMiss, seconds, targets, slots, pattern, choices
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        let kind = try c.decode(String.self, forKey: .kind)
        switch kind {
        case "count": self = .count(n: try c.decode(Int.self, forKey: .n))
        case "sequence":
            self = .sequence(steps: try c.decode([Trigger].self, forKey: .steps),
                             resetOnMiss: try c.decodeIfPresent(Bool.self, forKey: .resetOnMiss) ?? true)
        case "hold": self = .hold(seconds: try c.decode(Double.self, forKey: .seconds))
        case "collect": self = .collect(targets: try c.decode([String].self, forKey: .targets))
        case "slots": self = .slots(try c.decode([String: String].self, forKey: .slots))
        case "pattern": self = .pattern(try c.decode([String].self, forKey: .pattern))
        case "random": self = .random(choices: try c.decode([String].self, forKey: .choices))
        default:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "知らない記憶: \(kind)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        try c.encode(kind, forKey: .kind)
        switch self {
        case .count(let n): try c.encode(n, forKey: .n)
        case .sequence(let steps, let reset):
            try c.encode(steps, forKey: .steps)
            try c.encode(reset, forKey: .resetOnMiss)
        case .hold(let sec): try c.encode(sec, forKey: .seconds)
        case .collect(let targets): try c.encode(targets, forKey: .targets)
        case .slots(let slots): try c.encode(slots, forKey: .slots)
        case .pattern(let p): try c.encode(p, forKey: .pattern)
        case .random(let choices): try c.encode(choices, forKey: .choices)
        }
    }
}

// MARK: - 結果

/// 出す物：アイテム・小問のカード・形のどれか。JSON では "item" / "question" / "model" のどれか 1 つの項目。
public enum ShowWhat: Equatable, Sendable, Codable {
    case item(String)
    case question(String)
    case model(String)

    enum K: String, CodingKey { case item, question, model }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        if let v = try c.decodeIfPresent(String.self, forKey: .item) {
            self = .item(v)
        } else if let v = try c.decodeIfPresent(String.self, forKey: .question) {
            self = .question(v)
        } else {
            self = .model(try c.decode(String.self, forKey: .model))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        switch self {
        case .item(let v): try c.encode(v, forKey: .item)
        case .question(let v): try c.encode(v, forKey: .question)
        case .model(let v): try c.encode(v, forKey: .model)
        }
    }
}

public enum TextStyle: String, Codable, Sendable {
    case plain, glow, handwritten
}

public enum EffectKind: String, Codable, Sendable {
    case glow, shake, sparkle, open
    /// ブラックライトを当てたように、紫の光で照らして見えないインクを浮かび上がらせる
    case blacklight
}

/// 物をどこへ動かすか（結果 moveThing）
public enum MoveTarget: String, Codable, Sendable, CaseIterable {
    /// 置き場所へ（places の最初。distance があれば、その距離だけ近づく）
    case place
    /// 置き場所を順に通る道（places）
    case path
    /// 遊ぶ人に近づく（★0.5m 手前で止まる。distance があれば、その距離だけ）
    case towardPlayer
    /// 遊ぶ人から離れる（distance、なしなら ★1m）
    case awayFromPlayer

    public var label: String {
        switch self {
        case .place: "置き場所へ"
        case .path: "道を進む"
        case .towardPlayer: "遊ぶ人に近づく"
        case .awayFromPlayer: "遊ぶ人から離れる"
        }
    }
}

public enum HapticStyle: String, Codable, Sendable {
    case light, success, error
}

public enum Action: Equatable, Sendable {
    case show(place: String, what: ShowWhat)
    /// what が nil なら、その置き場所に出している物を全部消す
    case hide(place: String, what: ShowWhat?)
    /// seconds があれば、その秒で消える（0.5〜60）
    case showText(text: String, place: String, style: TextStyle, seconds: Double? = nil)
    case reveal(text: String, place: String)
    case magnify(text: String, place: String)
    case give(item: String)
    case take(item: String)
    case setFlag(flag: String, value: Bool)
    case addCounter(counter: String, value: Int)
    case solve(question: String)
    case openQuestion(question: String)
    case message(text: String)
    case effect(effect: EffectKind, place: String)
    case sound(name: String)
    case haptic(style: HapticStyle)
    case drawLines(places: [String], close: Bool)
    /// 写真に意味を付ける（撮った・そろったできごとならその写真、ほかなら最後に撮った写真）
    case tagPhoto(tag: String)
    /// 物の写り方を変える（hidden で部屋からいなくなる。M8）
    case setVisibility(thing: String, visibility: ThingVisibility)
    /// 物を動かす（M8）
    case moveThing(thing: String, to: MoveTarget, places: [String] = [], distance: Double? = nil, speed: Double? = nil, loop: Bool? = nil)
    /// 物の向きを変える（M8）
    case faceThing(thing: String, facing: ThingFacing, place: String? = nil)
    /// 物の動き方を変える（M8）
    case setMotion(thing: String, motion: ThingMotion)
    /// 物に吹き出しでしゃべらせる（空なら消す。M8）
    case speak(thing: String, text: String)
    /// 物にアイテムや札を持たせる（両方なしで手放す。M8）
    case holdThing(thing: String, item: String?, text: String?)
    /// 閉じ込める：今の写真に写っていた物（thing を書けばその物だけ）が写真の中に入る（M8）
    case capture(thing: String?)
    /// 放す：使った写真に閉じ込めた物が、その場所（なしなら使った相手）に出てくる（M8）
    case release(place: String?)
    /// あらかじめ撮った写真を渡す（M8）
    case givePhoto(preset: String)
    /// 謎カードに手がかりを 1 つ足す
    case clue(question: String, text: String)
    case nextTurn
    case clear

    public var kind: String {
        switch self {
        case .show: "show"
        case .hide: "hide"
        case .showText: "showText"
        case .reveal: "reveal"
        case .magnify: "magnify"
        case .give: "give"
        case .take: "take"
        case .setFlag: "setFlag"
        case .addCounter: "addCounter"
        case .solve: "solve"
        case .openQuestion: "openQuestion"
        case .message: "message"
        case .effect: "effect"
        case .sound: "sound"
        case .haptic: "haptic"
        case .drawLines: "drawLines"
        case .tagPhoto: "tagPhoto"
        case .setVisibility: "setVisibility"
        case .moveThing: "moveThing"
        case .faceThing: "faceThing"
        case .setMotion: "setMotion"
        case .speak: "speak"
        case .holdThing: "holdThing"
        case .capture: "capture"
        case .release: "release"
        case .givePhoto: "givePhoto"
        case .clue: "clue"
        case .nextTurn: "nextTurn"
        case .clear: "clear"
        }
    }

    /// 進み方に関わらない、見た目や手がかりだけの結果か
    var isDecoration: Bool {
        switch self {
        case .clue, .haptic, .sound, .message, .effect: true
        default: false
        }
    }

    /// 置き場所に何かを出す結果か（遊びの状態の visible に残す）
    var place: String? {
        switch self {
        case .show(let p, _), .hide(let p, _), .showText(_, let p, _, _), .reveal(_, let p),
             .magnify(_, let p), .effect(_, let p):
            p
        default:
            nil
        }
    }
}

extension Action: Codable {
    enum K: String, CodingKey {
        case kind, place, what, text, style, item, flag, value, counter, question, effect, name, places, close, seconds, tag
        case thing, visibility, to, distance, speed, loop, facing, motion, preset
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        let kind = try c.decode(String.self, forKey: .kind)
        func s(_ k: K) throws -> String { try c.decode(String.self, forKey: k) }
        switch kind {
        case "show": self = .show(place: try s(.place), what: try c.decode(ShowWhat.self, forKey: .what))
        case "hide": self = .hide(place: try s(.place), what: try c.decodeIfPresent(ShowWhat.self, forKey: .what))
        case "showText":
            self = .showText(text: try s(.text), place: try s(.place),
                             style: try c.decodeIfPresent(TextStyle.self, forKey: .style) ?? .plain,
                             seconds: try c.decodeIfPresent(Double.self, forKey: .seconds))
        case "reveal": self = .reveal(text: try s(.text), place: try s(.place))
        case "magnify": self = .magnify(text: try s(.text), place: try s(.place))
        case "give": self = .give(item: try s(.item))
        case "take": self = .take(item: try s(.item))
        case "setFlag": self = .setFlag(flag: try s(.flag), value: try c.decodeIfPresent(Bool.self, forKey: .value) ?? true)
        case "addCounter": self = .addCounter(counter: try s(.counter), value: try c.decodeIfPresent(Int.self, forKey: .value) ?? 1)
        case "solve": self = .solve(question: try s(.question))
        case "openQuestion": self = .openQuestion(question: try s(.question))
        case "message": self = .message(text: try s(.text))
        case "effect": self = .effect(effect: try c.decode(EffectKind.self, forKey: .effect), place: try s(.place))
        case "sound": self = .sound(name: try s(.name))
        case "haptic": self = .haptic(style: try c.decode(HapticStyle.self, forKey: .style))
        case "drawLines":
            self = .drawLines(places: try c.decode([String].self, forKey: .places),
                              close: try c.decodeIfPresent(Bool.self, forKey: .close) ?? false)
        case "tagPhoto": self = .tagPhoto(tag: try s(.tag))
        case "setVisibility":
            self = .setVisibility(thing: try s(.thing), visibility: try c.decode(ThingVisibility.self, forKey: .visibility))
        case "moveThing":
            self = .moveThing(thing: try s(.thing), to: try c.decode(MoveTarget.self, forKey: .to),
                              places: try c.decodeIfPresent([String].self, forKey: .places) ?? [],
                              distance: try c.decodeIfPresent(Double.self, forKey: .distance),
                              speed: try c.decodeIfPresent(Double.self, forKey: .speed),
                              loop: try c.decodeIfPresent(Bool.self, forKey: .loop))
        case "faceThing":
            self = .faceThing(thing: try s(.thing), facing: try c.decode(ThingFacing.self, forKey: .facing),
                              place: try c.decodeIfPresent(String.self, forKey: .place))
        case "setMotion": self = .setMotion(thing: try s(.thing), motion: try c.decode(ThingMotion.self, forKey: .motion))
        case "speak": self = .speak(thing: try s(.thing), text: try c.decodeIfPresent(String.self, forKey: .text) ?? "")
        case "holdThing":
            self = .holdThing(thing: try s(.thing), item: try c.decodeIfPresent(String.self, forKey: .item),
                              text: try c.decodeIfPresent(String.self, forKey: .text))
        case "capture": self = .capture(thing: try c.decodeIfPresent(String.self, forKey: .thing))
        case "release": self = .release(place: try c.decodeIfPresent(String.self, forKey: .place))
        case "givePhoto": self = .givePhoto(preset: try s(.preset))
        case "clue": self = .clue(question: try s(.question), text: try s(.text))
        case "nextTurn": self = .nextTurn
        case "clear": self = .clear
        default:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "知らない結果: \(kind)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        try c.encode(kind, forKey: .kind)
        switch self {
        case .show(let p, let what):
            try c.encode(p, forKey: .place)
            try c.encode(what, forKey: .what)
        case .hide(let p, let what):
            try c.encode(p, forKey: .place)
            try c.encodeIfPresent(what, forKey: .what)
        case .showText(let text, let p, let style, let seconds):
            try c.encode(text, forKey: .text)
            try c.encode(p, forKey: .place)
            try c.encode(style, forKey: .style)
            try c.encodeIfPresent(seconds, forKey: .seconds)
        case .tagPhoto(let tag):
            try c.encode(tag, forKey: .tag)
        case .setVisibility(let t, let v):
            try c.encode(t, forKey: .thing)
            try c.encode(v, forKey: .visibility)
        case .moveThing(let t, let to, let places, let dist, let speed, let loop):
            try c.encode(t, forKey: .thing)
            try c.encode(to, forKey: .to)
            if !places.isEmpty { try c.encode(places, forKey: .places) }
            try c.encodeIfPresent(dist, forKey: .distance)
            try c.encodeIfPresent(speed, forKey: .speed)
            try c.encodeIfPresent(loop, forKey: .loop)
        case .faceThing(let t, let facing, let p):
            try c.encode(t, forKey: .thing)
            try c.encode(facing, forKey: .facing)
            try c.encodeIfPresent(p, forKey: .place)
        case .setMotion(let t, let m):
            try c.encode(t, forKey: .thing)
            try c.encode(m, forKey: .motion)
        case .speak(let t, let text):
            try c.encode(t, forKey: .thing)
            try c.encode(text, forKey: .text)
        case .holdThing(let t, let item, let text):
            try c.encode(t, forKey: .thing)
            try c.encodeIfPresent(item, forKey: .item)
            try c.encodeIfPresent(text, forKey: .text)
        case .capture(let t):
            try c.encodeIfPresent(t, forKey: .thing)
        case .release(let p):
            try c.encodeIfPresent(p, forKey: .place)
        case .givePhoto(let preset):
            try c.encode(preset, forKey: .preset)
        case .reveal(let text, let p), .magnify(let text, let p):
            try c.encode(text, forKey: .text)
            try c.encode(p, forKey: .place)
        case .give(let item), .take(let item):
            try c.encode(item, forKey: .item)
        case .setFlag(let flag, let value):
            try c.encode(flag, forKey: .flag)
            try c.encode(value, forKey: .value)
        case .addCounter(let counter, let value):
            try c.encode(counter, forKey: .counter)
            try c.encode(value, forKey: .value)
        case .solve(let q), .openQuestion(let q):
            try c.encode(q, forKey: .question)
        case .message(let text):
            try c.encode(text, forKey: .text)
        case .effect(let effect, let p):
            try c.encode(effect, forKey: .effect)
            try c.encode(p, forKey: .place)
        case .sound(let name):
            try c.encode(name, forKey: .name)
        case .haptic(let style):
            try c.encode(style, forKey: .style)
        case .drawLines(let places, let close):
            try c.encode(places, forKey: .places)
            try c.encode(close, forKey: .close)
        case .clue(let q, let text):
            try c.encode(q, forKey: .question)
            try c.encode(text, forKey: .text)
        case .nextTurn, .clear:
            break
        }
    }
}
