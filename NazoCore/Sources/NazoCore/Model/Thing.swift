import Foundation

// 物（data-model.md「物（Thing）」）。見た目（データだけ）とふるまい（どの物にも付けられる部品）を分ける。
// 幽霊・猫・蝶などを専用に作らず、部屋に置くものはすべて同じ「物」で表す。

/// 写り方：AR の画面・外カメの写真・内カメの写真のどれに出るか
public enum ThingVisibility: String, Codable, Sendable, CaseIterable {
    case normal, screenOnly, photoOnly, backOnly, frontOnly, hidden

    /// AR の画面に出るか
    public var onScreen: Bool { self == .normal || self == .screenOnly || self == .backOnly }

    /// そのカメラの写真に写るか
    public func inPhoto(_ camera: CameraSide) -> Bool {
        switch self {
        case .normal, .photoOnly: true
        case .backOnly: camera == .back
        case .frontOnly: camera == .front
        case .screenOnly, .hidden: false
        }
    }

    public var label: String {
        switch self {
        case .normal: "ふつう"
        case .screenOnly: "画面だけ"
        case .photoOnly: "写真だけ"
        case .backOnly: "外カメだけ"
        case .frontOnly: "内カメだけ"
        case .hidden: "部屋にいない"
        }
    }
}

/// 内カメの写真での左右
public enum MirrorMode: String, Codable, Sendable, CaseIterable {
    /// 読めるように直す（★仮：既定）
    case readable
    /// 反転のまま（鏡文字）
    case mirrored
}

/// 動き方（見た目だけ。判定には使わない）
public enum ThingMotion: String, Codable, Sendable, CaseIterable {
    case none, float, sway, blink, spin

    public var label: String {
        switch self {
        case .none: "なし"
        case .float: "浮く"
        case .sway: "揺れる"
        case .blink: "点滅する"
        case .spin: "回る"
        }
    }
}

/// 向く
public enum ThingFacing: String, Codable, Sendable, CaseIterable {
    /// 遊ぶ人の方（既定）
    case player
    /// ある置き場所の方
    case place
    /// 置いたときの向き
    case fixed

    public var label: String {
        switch self {
        case .player: "遊ぶ人の方"
        case .place: "置き場所の方"
        case .fixed: "固定"
        }
    }
}

/// 見た目。素材・絵・文字の少なくとも 1 つ
public struct ThingLook: Codable, Equatable, Sendable {
    /// アプリに入れておく素材の名前（ThingAsset）
    public var asset: String?
    /// 作る人の絵（images フォルダの画像の名前）
    public var image: String?
    /// 板に書く文字
    public var text: String?

    public init(asset: String? = nil, image: String? = nil, text: String? = nil) {
        self.asset = asset
        self.image = image
        self.text = text
    }

    public var isEmpty: Bool { (asset ?? "").isEmpty && (image ?? "").isEmpty && (text ?? "").isEmpty }
}

/// アプリに入れておく素材（★仮の一覧）。絵はアプリ側で用意する
public enum ThingAsset: String, CaseIterable, Sendable {
    case ghost, cat, butterfly, doll, arrow, star, envelope, key, box, chest

    public var label: String {
        switch self {
        case .ghost: "幽霊"
        case .cat: "猫"
        case .butterfly: "蝶"
        case .doll: "人形"
        case .arrow: "矢印"
        case .star: "星"
        case .envelope: "封筒"
        case .key: "鍵"
        case .box: "箱"
        case .chest: "宝箱"
        }
    }
}

/// 動き：点から点へ、決めた速さで進む
public struct ThingRoute: Codable, Equatable, Sendable {
    /// 通る置き場所（作る画面で選ぶ）。points がなければ、これの位置を点にする
    public var places: [String]?
    /// 通る点（部屋の中、m。数 3 個ずつ）。最初の点が動き始めた所
    public var points: [[Double]]?
    /// 進む速さ（m／秒）。0 なら一瞬で最後の点へ
    public var speed: Double?
    /// 動き始めた経過秒
    public var startedAt: Double?
    /// 最後の点まで行ったら最初へ戻って繰り返す
    public var loop: Bool?

    public static let defaultSpeed = 0.3

    public init(places: [String]? = nil, points: [[Double]]? = nil, speed: Double? = nil, startedAt: Double? = nil, loop: Bool? = nil) {
        self.places = places
        self.points = points
        self.speed = speed
        self.startedAt = startedAt
        self.loop = loop
    }
}

/// ふるまい。どれも「なし」にでき、なしなら既定の値
public struct ThingBehavior: Codable, Equatable, Sendable {
    public var visibility: ThingVisibility?
    public var mirror: MirrorMode?
    public var motion: ThingMotion?
    public var facing: ThingFacing?
    public var facingPlace: String?
    public var speech: String?
    public var holdItem: String?
    public var holdText: String?
    public var route: ThingRoute?

    public init(visibility: ThingVisibility? = nil, mirror: MirrorMode? = nil, motion: ThingMotion? = nil,
                facing: ThingFacing? = nil, facingPlace: String? = nil, speech: String? = nil,
                holdItem: String? = nil, holdText: String? = nil, route: ThingRoute? = nil) {
        self.visibility = visibility
        self.mirror = mirror
        self.motion = motion
        self.facing = facing
        self.facingPlace = facingPlace
        self.speech = speech
        self.holdItem = holdItem
        self.holdText = holdText
        self.route = route
    }

    public var effectiveVisibility: ThingVisibility { visibility ?? .normal }
    public var effectiveMirror: MirrorMode { mirror ?? .readable }
    public var effectiveMotion: ThingMotion { motion ?? ThingMotion.none }
    public var effectiveFacing: ThingFacing { facing ?? .player }
}

/// 物：置き場所にいて、見た目とふるまいを持つ
public struct Thing: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var look: ThingLook
    /// はじめにいる置き場所
    public var place: String
    /// 板の高さ（m。なしなら ★0.3）
    public var size: Double?
    public var behavior: ThingBehavior

    public static let defaultSize = 0.3

    public init(id: String, label: String, look: ThingLook, place: String, size: Double? = nil, behavior: ThingBehavior = ThingBehavior()) {
        self.id = id
        self.label = label
        self.look = look
        self.place = place
        self.size = size
        self.behavior = behavior
    }

    enum CodingKeys: String, CodingKey { case id, label, look, place, size, behavior }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? id
        look = try c.decodeIfPresent(ThingLook.self, forKey: .look) ?? ThingLook()
        place = try c.decode(String.self, forKey: .place)
        size = try c.decodeIfPresent(Double.self, forKey: .size)
        behavior = try c.decodeIfPresent(ThingBehavior.self, forKey: .behavior) ?? ThingBehavior()
    }

    public var effectiveSize: Double { size ?? Self.defaultSize }
}

/// 物の今の状態（遊びの状態の things）
public struct ThingState: Codable, Equatable, Sendable {
    /// 今いる置き場所（動いている間は、最後に止まった置き場所）
    public var place: String
    public var behavior: ThingBehavior
    /// 閉じ込められている写真の ID（なしなら部屋にいる）
    public var capturedIn: String?

    public init(place: String, behavior: ThingBehavior, capturedIn: String? = nil) {
        self.place = place
        self.behavior = behavior
        self.capturedIn = capturedIn
    }

    /// 部屋にいるか（閉じ込められていない・hidden でない）
    public var inRoom: Bool { capturedIn == nil && behavior.effectiveVisibility != .hidden }
}

// MARK: - 動きの計算

public enum ThingMath {
    /// 遊ぶ人に近づくとき、この距離の手前で止まる（m、★仮）
    public static let approachStop = 0.5
    /// 遊ぶ人から離れる距離（m、★仮）
    public static let awayDistance = 1.0

    /// 動きの点の列（places があれば置き場所の位置）
    public static func points(of route: ThingRoute, course: Course) -> [[Double]] {
        if let pts = route.points, !pts.isEmpty { return pts.filter { $0.count == 3 } }
        return (route.places ?? []).compactMap { id in
            course.place(id).flatMap { $0.transform.count == 16 ? Vec3.position(of: $0.transform).array : nil }
        }
    }

    /// 物の今の位置（部屋の中、m）。経過秒から計算する（AR の表示も同じ計算を使う）
    public static func position(_ s: ThingState, course: Course, at elapsed: Double) -> [Double]? {
        if let route = s.behavior.route {
            let pts = points(of: route, course: course)
            if !pts.isEmpty { return position(along: pts, route: route, at: elapsed) }
        }
        guard let p = course.place(s.place), p.transform.count == 16 else { return nil }
        return Vec3.position(of: p.transform).array
    }

    /// 点の列の上で、経過秒のときにいる所
    public static func position(along pts: [[Double]], route: ThingRoute, at elapsed: Double) -> [Double] {
        let vs = pts.compactMap(Vec3.init)
        guard let first = vs.first else { return [0, 0, 0] }
        let speed = route.speed ?? ThingRoute.defaultSpeed
        guard vs.count > 1 else { return first.array }
        guard speed > 0 else { return vs.last!.array }
        let loop = route.loop ?? false
        var path = vs
        if loop { path.append(first) }
        let lengths = zip(path, path.dropFirst()).map { ($1 - $0).length }
        let total = lengths.reduce(0, +)
        guard total > 0 else { return first.array }
        var d = max(0, elapsed - (route.startedAt ?? 0)) * speed
        if loop {
            d = d.truncatingRemainder(dividingBy: total)
        } else if d >= total {
            return vs.last!.array
        }
        for (i, len) in lengths.enumerated() {
            if d <= len {
                let t = len > 0 ? d / len : 0
                return (path[i] + (path[i + 1] - path[i]) * t).array
            }
            d -= len
        }
        return path.last!.array
    }

    /// 動きの点（今の位置で使う代表の点。詰みのチェックで、物を撮れる所を探すのに使う）
    static func candidatePositions(_ s: ThingState, course: Course) -> [Vec3] {
        var out: [Vec3] = []
        if let route = s.behavior.route { out += points(of: route, course: course).compactMap(Vec3.init) }
        if let p = course.place(s.place), p.transform.count == 16 { out.append(Vec3.position(of: p.transform)) }
        return out
    }
}
