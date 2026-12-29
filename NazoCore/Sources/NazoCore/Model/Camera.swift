import Foundation

// カメラと写真（data-model.md「カメラと写真」・rule-engine.md「カメラ」）。
// 数を入れれば判定できる形にして、AR なしでテストできるようにする。

/// カメラのアイテム ID（★仮）
public let cameraItemID = "camera"

/// 1 コースに残せる写真の数（★仮）。上限は遊ぶ画面が守る
public let maxPhotos = 30

/// どちらのカメラか
public enum CameraSide: String, Codable, Sendable, CaseIterable {
    /// 外カメ（スマホの -Z の方を向く）
    case back
    /// 内カメ（画面の方を向く）
    case front
}

/// カメラの設定（コースの camera。M8）
public struct CameraSettings: Codable, Equatable, Sendable {
    /// フィルムの枚数（なしなら無制限。1〜99）。写真を消しても戻らない（★仮）
    public var film: Int?
    /// 内カメで撮れるか（なしなら はい ★仮）
    public var front: Bool?
    /// 写ったとみなす距離の上限（m。なしなら ★3）
    public var photoDistance: Double?

    public init(film: Int? = nil, front: Bool? = nil, photoDistance: Double? = nil) {
        self.film = film
        self.front = front
        self.photoDistance = photoDistance
    }
}

/// あらかじめ撮った写真（コースの presetPhotos。M8）
public struct PresetPhoto: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    /// images フォルダの画像の名前
    public var image: String
    public var label: String
    /// 写っている物・置き場所・アイテム
    public var shows: [String]
    public var tags: [String]?

    public init(id: String, image: String, label: String, shows: [String] = [], tags: [String]? = nil) {
        self.id = id
        self.image = image
        self.label = label
        self.shows = shows
        self.tags = tags
    }
}

/// 写真の絞り込み：「どんな写真か」。全部なしなら、どの写真でも合う（rule-engine.md「写真の絞り込み」）
public struct PhotoFilter: Codable, Equatable, Sendable, ExpressibleByArrayLiteral {
    /// 写っている物・置き場所・アイテム（全部）
    public var shows: [String]?
    /// そろう絵の置き場所。その視点から撮った
    public var from: String?
    /// この置き場所の近くから撮った
    public var near: String?
    /// near の距離（m。なしなら ★1）
    public var nearDistance: Double?
    public var camera: CameraSide?
    /// 顔が写っていた
    public var face: Bool?
    /// 画面を見ていないときに撮った
    public var notWatching: Bool?
    /// 何枚目の写真か
    public var index: Int?
    /// この意味が付いている
    public var tag: String?
    /// あらかじめ撮ったこの写真
    public var preset: String?

    public static let defaultNearDistance = 1.0
    /// どの写真でも合う
    public static let any = PhotoFilter(shows: nil)

    public init(shows: [String]? = nil, from: String? = nil, near: String? = nil, nearDistance: Double? = nil,
                camera: CameraSide? = nil, face: Bool? = nil, notWatching: Bool? = nil, index: Int? = nil,
                tag: String? = nil, preset: String? = nil) {
        self.shows = shows
        self.from = from
        self.near = near
        self.nearDistance = nearDistance
        self.camera = camera
        self.face = face
        self.notWatching = notWatching
        self.index = index
        self.tag = tag
        self.preset = preset
    }

    /// ["p1", "p2"] と書けば「p1 と p2 が写っている写真」
    public init(arrayLiteral elements: String...) {
        self.init(shows: elements)
    }

    /// JSON：文字の配列なら写っている物だけ、オブジェクトなら全部の空欄
    public init(from decoder: Decoder) throws {
        if let list = try? decoder.singleValueContainer().decode([String].self) {
            self.init(shows: list)
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(shows: try c.decodeIfPresent([String].self, forKey: .shows),
                  from: try c.decodeIfPresent(String.self, forKey: .from),
                  near: try c.decodeIfPresent(String.self, forKey: .near),
                  nearDistance: try c.decodeIfPresent(Double.self, forKey: .nearDistance),
                  camera: try c.decodeIfPresent(CameraSide.self, forKey: .camera),
                  face: try c.decodeIfPresent(Bool.self, forKey: .face),
                  notWatching: try c.decodeIfPresent(Bool.self, forKey: .notWatching),
                  index: try c.decodeIfPresent(Int.self, forKey: .index),
                  tag: try c.decodeIfPresent(String.self, forKey: .tag),
                  preset: try c.decodeIfPresent(String.self, forKey: .preset))
    }

    enum CodingKeys: String, CodingKey {
        case shows, from, near, nearDistance, camera, face, notWatching, index, tag, preset
    }

    /// 写っている物だけなら、文字の配列で書く（M7 の形）
    public func encode(to encoder: Encoder) throws {
        if let s = shows, PhotoFilter(shows: s) == self {
            var c = encoder.singleValueContainer()
            try c.encode(s)
            return
        }
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(shows, forKey: .shows)
        try c.encodeIfPresent(from, forKey: .from)
        try c.encodeIfPresent(near, forKey: .near)
        try c.encodeIfPresent(nearDistance, forKey: .nearDistance)
        try c.encodeIfPresent(camera, forKey: .camera)
        try c.encodeIfPresent(face, forKey: .face)
        try c.encodeIfPresent(notWatching, forKey: .notWatching)
        try c.encodeIfPresent(index, forKey: .index)
        try c.encodeIfPresent(tag, forKey: .tag)
        try c.encodeIfPresent(preset, forKey: .preset)
    }

    public var isEmpty: Bool { self == PhotoFilter.any }
    public var targets: [String] { shows ?? [] }

    /// 写っている物を足した絞り込み
    public func adding(shows more: [String]) -> PhotoFilter {
        guard !more.isEmpty else { return self }
        var f = self
        f.shows = (shows ?? []) + more.filter { !(shows ?? []).contains($0) }
        return f
    }

    /// 短い日本語の文（例「猫が写っている・内カメ」）
    public func summary(course: Course) -> String {
        func label(_ id: String) -> String {
            course.place(id)?.label ?? course.thing(id)?.label ?? course.item(id)?.name ?? id
        }
        var parts: [String] = []
        if let s = shows, !s.isEmpty { parts.append(s.map(label).joined(separator: "と") + "が写っている") }
        if let a = from { parts.append("\(label(a))の視点から") }
        if let n = near { parts.append("\(label(n))の近くから") }
        if let c = camera { parts.append(c == .front ? "内カメ" : "外カメ") }
        if face == true { parts.append("顔が写っている") }
        if notWatching == true { parts.append("見ていないときに撮った") }
        if let i = index { parts.append("\(i) 枚目") }
        if let t = tag { parts.append("意味「\(t)」") }
        if let p = preset { parts.append(course.presetPhoto(p)?.label ?? p) }
        return parts.isEmpty ? "どの写真でも" : parts.joined(separator: "・")
    }

    /// 写真が絞り込みに合うか
    public func matches(_ r: PhotoRecord, course: Course?) -> Bool {
        if let s = shows, !r.shows(s) { return false }
        if let c = camera, (r.camera ?? .back) != c { return false }
        if face == true, r.face != true { return false }
        if notWatching == true, r.watching != false { return false }
        if let i = index, r.index != i { return false }
        if let t = tag, !r.tags.contains(t) { return false }
        if let p = preset, r.preset != p { return false }
        if let art = from {
            guard r.preset == nil, let place = course?.place(art), PhotoMath.isFromViewpoint(place, shot: r.shot) else { return false }
        }
        if let n = near {
            guard r.preset == nil, let place = course?.place(n), place.transform.count == 16, let cam = Vec3(r.position) else { return false }
            if (cam - Vec3.position(of: place.transform)).length > (nearDistance ?? Self.defaultNearDistance) + PhotoMath.epsilon { return false }
        }
        return true
    }
}

/// AR の画面を見ている間、アプリが送るスマホの位置と向き（M8。視線の判定に使う）
public struct PoseSample: Codable, Equatable, Sendable {
    public var position: [Double]
    public var orientation: [Double]
    public var fovDeg: Double
    public var aspect: Double
    /// 遊ぶ人が画面を見ているか（顔の向きが取れない機種ではなし）
    public var watching: Bool?

    public init(position: [Double], orientation: [Double], fovDeg: Double = 60, aspect: Double = 0.75, watching: Bool? = nil) {
        self.position = position
        self.orientation = orientation
        self.fovDeg = fovDeg
        self.aspect = aspect
        self.watching = watching
    }

    public var shot: PhotoShot { PhotoShot(position: position, orientation: orientation, fovDeg: fovDeg, aspect: aspect) }
}

/// 物・置き場所ごとの視線の記録（遊びの状態の gaze）
public struct GazeState: Codable, Equatable, Sendable {
    /// 画面の中央に入り始めた経過秒
    public var since: Double?
    /// 見ている（中央に決めた秒だけ入った）
    public var looking: Bool
    /// 最後に見ていた経過秒（はじめは最初の pose の秒）
    public var lastSeen: Double

    public init(since: Double? = nil, looking: Bool = false, lastSeen: Double) {
        self.since = since
        self.looking = looking
        self.lastSeen = lastSeen
    }
}

/// 最後に届いたスマホの位置と向き
public struct PoseRecord: Codable, Equatable, Sendable {
    public var sample: PoseSample
    public var at: Double

    public init(sample: PoseSample, at: Double) {
        self.sample = sample
        self.at = at
    }
}

/// シャッターを押したときに、アプリが送るもの（撮った位置と向き）
public struct PhotoShot: Codable, Equatable, Sendable {
    /// カメラの位置（部屋の中、m）
    public var position: [Double]
    /// カメラの向き（回転の四元数 x, y, z, w。カメラは -Z の方を向く）
    public var orientation: [Double]
    /// 縦の画角（度）
    public var fovDeg: Double
    /// 画面の横 ÷ 縦
    public var aspect: Double
    /// スマホの床からの高さ（m）
    public var phoneHeight: Double?
    /// どちらのカメラか（なしなら外カメ。M8）
    public var camera: CameraSide?
    /// 顔が写っていたか（内カメのときだけ。M8）
    public var face: Bool?
    /// 画面を見ていたか（取れない機種ではなし。M8）
    public var watching: Bool?

    public init(position: [Double], orientation: [Double], fovDeg: Double = 60, aspect: Double = 0.75,
                phoneHeight: Double? = nil, camera: CameraSide? = nil, face: Bool? = nil, watching: Bool? = nil) {
        self.position = position
        self.orientation = orientation
        self.fovDeg = fovDeg
        self.aspect = aspect
        self.phoneHeight = phoneHeight
        self.camera = camera
        self.face = face
        self.watching = watching
    }

    public var side: CameraSide { camera ?? .back }

    /// 写る向き（内カメは、スマホの向きを上の軸のまわりに 180° 回した向き）
    var lensOrientation: Quat? {
        guard let q = Quat(orientation) else { return nil }
        return side == .front ? q * Quat.yaw(180) : q
    }

    /// 4×4 の行列（列優先）の位置と向きで撮った写真（置き場所の transform など）
    public init(transform m: [Double], fovDeg: Double = 60, aspect: Double = 0.75, phoneHeight: Double? = nil) {
        self.init(position: Vec3.position(of: m).array, orientation: Quat(matrix: m).array,
                  fovDeg: fovDeg, aspect: aspect, phoneHeight: phoneHeight)
    }
}

/// 写真 1 枚の記録。写っていた物と意味はエンジンが決める
public struct PhotoRecord: Codable, Equatable, Sendable {
    public var id: String
    public var takenAt: Double
    public var turn: String?
    public var position: [Double]
    public var orientation: [Double]
    public var fovDeg: Double
    public var aspect: Double
    public var phoneHeight: Double?
    /// 写っていた置き場所
    public var places: [String]
    /// 写っていた置き場所に、そのとき出ていたアイテム
    public var items: [String]
    /// この写真に付いた意味（そろった写真には "align:置き場所 ID"）
    public var tags: [String]
    /// 何枚目か（1 から。消しても詰めない。M8）
    public var index: Int?
    /// どちらのカメラか（なしなら外カメ。M8）
    public var camera: CameraSide?
    /// 顔が写っていたか（M8）
    public var face: Bool?
    /// 撮ったとき画面を見ていたか（M8）
    public var watching: Bool?
    /// 写っていた物（M8）
    public var things: [String]?
    /// あらかじめ撮った写真から渡したものなら、その ID（M8）
    public var preset: String?

    public init(id: String, takenAt: Double, turn: String?, shot: PhotoShot,
                places: [String] = [], items: [String] = [], tags: [String] = []) {
        camera = shot.camera
        face = shot.face
        watching = shot.watching
        self.id = id
        self.takenAt = takenAt
        self.turn = turn
        position = shot.position
        orientation = shot.orientation
        fovDeg = shot.fovDeg
        aspect = shot.aspect
        phoneHeight = shot.phoneHeight
        self.places = places
        self.items = items
        self.tags = tags
    }

    public var shot: PhotoShot {
        PhotoShot(position: position, orientation: orientation, fovDeg: fovDeg, aspect: aspect, phoneHeight: phoneHeight,
                  camera: camera, face: face, watching: watching)
    }

    /// 書いた置き場所・アイテム・物が全部写っているか（空なら何でも合う）
    public func shows(_ targets: [String]) -> Bool {
        targets.allSatisfy { places.contains($0) || items.contains($0) || (things ?? []).contains($0) }
    }

    /// 写っていた物・置き場所・アイテムの全部
    public var shown: [String] { places + items + (things ?? []) }

    public static func alignTag(_ place: String) -> String { "align:\(place)" }
}

/// そろう絵：決めた視点から見たときだけ、散らばった破片が 1 枚の絵（文字）になる。置き場所の transform が視点。
public struct AlignArt: Codable, Equatable, Sendable {
    public var text: String?
    public var image: String?
    public var pieces: Int
    public var depthMin: Double
    public var depthMax: Double
    public var spanDeg: Double
    /// 絵の横 ÷ 縦（なしなら、文字は文字数、絵は 1.5 ★仮）
    public var aspect: Double?
    public var seed: Int
    public var distance: Double
    public var angleDeg: Double
    /// ★最初は出さない
    public var guide: Bool?
    /// 破片の写り方（なしなら normal。M8）
    public var visibility: ThingVisibility?

    public static let defaultPieces = 6
    public static let defaultDepthMin = 0.5
    public static let defaultDepthMax = 2.5
    public static let defaultSpanDeg = 30.0
    public static let defaultDistance = 0.3
    public static let defaultAngleDeg = 10.0

    public init(text: String? = nil, image: String? = nil, pieces: Int = AlignArt.defaultPieces,
                depthMin: Double = AlignArt.defaultDepthMin, depthMax: Double = AlignArt.defaultDepthMax,
                spanDeg: Double = AlignArt.defaultSpanDeg, aspect: Double? = nil, seed: Int = 1,
                distance: Double = AlignArt.defaultDistance, angleDeg: Double = AlignArt.defaultAngleDeg, guide: Bool? = nil) {
        self.text = text
        self.image = image
        self.pieces = pieces
        self.depthMin = depthMin
        self.depthMax = depthMax
        self.spanDeg = spanDeg
        self.aspect = aspect
        self.seed = seed
        self.distance = distance
        self.angleDeg = angleDeg
        self.guide = guide
    }

    enum CodingKeys: String, CodingKey {
        case text, image, pieces, depthMin, depthMax, spanDeg, aspect, seed, distance, angleDeg, guide, visibility
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decodeIfPresent(String.self, forKey: .text)
        image = try c.decodeIfPresent(String.self, forKey: .image)
        pieces = try c.decodeIfPresent(Int.self, forKey: .pieces) ?? Self.defaultPieces
        depthMin = try c.decodeIfPresent(Double.self, forKey: .depthMin) ?? Self.defaultDepthMin
        depthMax = try c.decodeIfPresent(Double.self, forKey: .depthMax) ?? Self.defaultDepthMax
        spanDeg = try c.decodeIfPresent(Double.self, forKey: .spanDeg) ?? Self.defaultSpanDeg
        aspect = try c.decodeIfPresent(Double.self, forKey: .aspect)
        seed = try c.decodeIfPresent(Int.self, forKey: .seed) ?? 1
        distance = try c.decodeIfPresent(Double.self, forKey: .distance) ?? Self.defaultDistance
        angleDeg = try c.decodeIfPresent(Double.self, forKey: .angleDeg) ?? Self.defaultAngleDeg
        guide = try c.decodeIfPresent(Bool.self, forKey: .guide)
        visibility = try c.decodeIfPresent(ThingVisibility.self, forKey: .visibility)
    }

    /// 実際に使う横 ÷ 縦
    public var effectiveAspect: Double {
        if let a = aspect, a > 0 { return a }
        if let t = text, !t.isEmpty { return Double(t.count) }
        return 1.5
    }
}

/// 破片 1 つ（視点から見た格子の 1 マス）
public struct AlignPiece: Equatable, Sendable {
    public var index: Int
    public var row: Int
    public var col: Int
    public var rows: Int
    public var cols: Int
    /// 視点の座標での位置（視点は原点で -Z を向く。破片の向きは視点と同じで、表が視点の方を向く）
    public var local: [Double]
    /// 部屋の中の位置
    public var world: [Double]
    /// 破片の横・縦の大きさ（m）
    public var width: Double
    public var height: Double
    /// 視点からの奥行き（m。視点の向きに測る）
    public var depth: Double

    /// 絵の中の範囲（0〜1。u は左から、v は上から）
    public var uv: (u0: Double, v0: Double, u1: Double, v1: Double) {
        (Double(col) / Double(cols), Double(row) / Double(rows), Double(col + 1) / Double(cols), Double(row + 1) / Double(rows))
    }

    public static func == (a: AlignPiece, b: AlignPiece) -> Bool {
        a.index == b.index && a.row == b.row && a.col == b.col && a.local == b.local && a.world == b.world
            && a.width == b.width && a.height == b.height
    }
}

// MARK: - 計算

/// 写真と視点の計算（純粋な Swift。AR を使わない）
public enum PhotoMath {
    /// 写ったとみなす距離の上限（m、★仮）
    public static let maxDistance = 3.0
    /// 画面の中央のこの割合に入れば写った（★仮）
    public static let frameMargin = 0.9
    static let epsilon = 1e-6

    /// 視線：画面の中央のこの割合に入れば「見ている」（★仮）
    public static let gazeCenter = 0.3
    /// 視線：この秒だけ中央に入ったら「見た瞬間」（★仮）
    public static let gazeSeconds = 0.3
    /// この方向を向いている：向きのずれの上限（度、★仮）
    public static let facingAngle = 30.0

    /// 置き場所が写っていたか
    public static func isVisible(_ place: Place, in shot: PhotoShot, maxDistance: Double = PhotoMath.maxDistance) -> Bool {
        guard place.transform.count == 16 else { return false }
        return isVisible(point: Vec3.position(of: place.transform), rule: place.view, in: shot, maxDistance: maxDistance)
    }

    /// 点が写っていたか（物にも使う）
    public static func isVisible(point: [Double], in shot: PhotoShot, maxDistance: Double = PhotoMath.maxDistance) -> Bool {
        guard let p = Vec3(point) else { return false }
        return isVisible(point: p, rule: nil, in: shot, maxDistance: maxDistance)
    }

    static func isVisible(point p: Vec3, rule: ViewRule?, in shot: PhotoShot, maxDistance: Double = PhotoMath.maxDistance) -> Bool {
        guard let cam = Vec3(shot.position), let q = shot.lensOrientation else { return false }
        let d = p - cam
        let dist = d.length
        guard dist <= maxDistance + epsilon, inFrame(d, q: q, fovDeg: shot.fovDeg, aspect: shot.aspect, margin: frameMargin) else {
            return false
        }
        if let rule { return satisfies(rule, distance: dist, forward: q.forward, phoneHeight: shot.phoneHeight) }
        return true
    }

    /// カメラから見た向き d が、画面の中央の margin の割合に入るか（カメラの前にあるか）
    static func inFrame(_ d: Vec3, q: Quat, fovDeg: Double, aspect: Double, margin: Double) -> Bool {
        let z = d.dot(q.forward)
        guard z > epsilon else { return false }
        let tanV = tan(fovDeg * .pi / 360) * margin
        let tanH = tan(fovDeg * .pi / 360) * aspect * margin
        return abs(d.dot(q.right) / z) <= tanH + epsilon && abs(d.dot(q.up) / z) <= tanV + epsilon
    }

    /// 視線：その点が画面の中央（★30%）に入っているか
    public static func isCentered(point: [Double], pose: PoseSample) -> Bool {
        guard let p = Vec3(point), let cam = Vec3(pose.position), let q = Quat(pose.orientation) else { return false }
        return inFrame(p - cam, q: q, fovDeg: pose.fovDeg, aspect: pose.aspect, margin: gazeCenter)
    }

    /// 視界の外：画面の中にない（カメラの後ろ、または画角の外）
    public static func isOutOfView(point: [Double], pose: PoseSample) -> Bool {
        guard let p = Vec3(point), let cam = Vec3(pose.position), let q = Quat(pose.orientation) else { return true }
        return !inFrame(p - cam, q: q, fovDeg: pose.fovDeg, aspect: pose.aspect, margin: 1)
    }

    /// この方向を向いている：カメラの向きと、点への向きのずれが angle 以内
    public static func isFacing(point: [Double], pose: PoseSample, angle: Double = PhotoMath.facingAngle) -> Bool {
        guard let p = Vec3(point), let cam = Vec3(pose.position), let q = Quat(pose.orientation) else { return false }
        return q.forward.angleDeg(to: p - cam) <= angle + epsilon
    }

    /// 見え方の条件（AR の判定と同じ考え方）
    static func satisfies(_ rule: ViewRule, distance: Double, forward: Vec3, phoneHeight: Double?) -> Bool {
        if let m = rule.maxDistance, distance > m + epsilon { return false }
        if let h = phoneHeight {
            if let lo = rule.minHeight, h < lo - epsilon { return false }
            if let hi = rule.maxHeight, h > hi + epsilon { return false }
        }
        if let dir = rule.direction, let v = Vec3(dir), let maxAngle = rule.maxAngleDeg {
            if forward.angleDeg(to: v) > maxAngle + epsilon { return false }
        }
        return true
    }

    /// 視点（置き場所の transform）から撮られたか。distance・angle がなければ、そろう絵の値を使う。境目ちょうどはそろった
    public static func isFromViewpoint(_ place: Place, shot: PhotoShot, distance: Double? = nil, angle: Double? = nil) -> Bool {
        guard place.transform.count == 16, let cam = Vec3(shot.position), let q = shot.lensOrientation else { return false }
        let maxDist = distance ?? place.align?.distance ?? AlignArt.defaultDistance
        let maxAngle = angle ?? place.align?.angleDeg ?? AlignArt.defaultAngleDeg
        let view = Vec3.position(of: place.transform)
        let viewForward = Vec3.forward(of: place.transform)
        return (cam - view).length <= maxDist + epsilon && q.forward.angleDeg(to: viewForward) <= maxAngle + epsilon
    }

    /// 撮った位置と視点の、距離（m）と向きのずれ（度）
    public static func offset(from place: Place, shot: PhotoShot) -> (distance: Double, angle: Double)? {
        guard place.transform.count == 16, let cam = Vec3(shot.position), let q = Quat(shot.orientation) else { return nil }
        return ((cam - Vec3.position(of: place.transform)).length, q.forward.angleDeg(to: Vec3.forward(of: place.transform)))
    }

    // MARK: 破片の置き方

    /// そろう絵の破片。視点からはどの破片も元の絵の場所にちょうど重なる（rule-engine.md「破片の置き方」）。
    /// 格子を埋めるため、破片の数は 横 × 縦（例 7 → 8）になることがある。
    public static func pieces(for place: Place) -> [AlignPiece] {
        guard let art = place.align, place.transform.count == 16 else { return [] }
        let n = max(art.pieces, 1)
        let aspect = art.effectiveAspect
        let rows = max(1, Int((Double(n) / aspect).squareRoot().rounded()))
        let cols = max(1, Int((Double(n) / Double(rows)).rounded(.up)))
        let count = rows * cols
        let halfW = tan(art.spanDeg * .pi / 360)
        let halfH = halfW / aspect
        let cellW = 2 * halfW / Double(cols)
        let cellH = 2 * halfH / Double(rows)

        // 奥行き：範囲を等しく分けた段を、seed で決まる順に配る（となり同士が同じ奥行きにならない）
        let lo = min(art.depthMin, art.depthMax), hi = max(art.depthMin, art.depthMax)
        let levels = (0..<count).map { i in count == 1 ? (lo + hi) / 2 : lo + (hi - lo) * Double(i) / Double(count - 1) }
        var rng = PuzzleRandom(art.seed)
        let depths = rng.shuffled(levels)

        let m = place.transform
        return (0..<count).map { i in
            let row = i / cols, col = i % cols
            let x = -halfW + cellW * (Double(col) + 0.5)
            let y = halfH - cellH * (Double(row) + 0.5)
            let z = depths[i]
            let local = Vec3(x * z, y * z, -z)
            let world = Vec3.transform(m, local)
            return AlignPiece(index: i, row: row, col: col, rows: rows, cols: cols, local: local.array, world: world.array,
                              width: cellW * z, height: cellH * z, depth: z)
        }
    }
}

// MARK: - ベクトルと回転（内部用）

struct Vec3: Equatable {
    var x, y, z: Double

    init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    init?(_ a: [Double]) {
        guard a.count == 3 else { return nil }
        self.init(a[0], a[1], a[2])
    }

    var array: [Double] { [x, y, z] }
    var length: Double { (x * x + y * y + z * z).squareRoot() }
    var normalized: Vec3 { let l = length; return l > 0 ? Vec3(x / l, y / l, z / l) : self }

    func dot(_ o: Vec3) -> Double { x * o.x + y * o.y + z * o.z }
    func cross(_ o: Vec3) -> Vec3 { Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x) }

    func angleDeg(to o: Vec3) -> Double {
        let l = length * o.length
        guard l > 0 else { return 180 }
        return acos(max(-1, min(1, dot(o) / l))) * 180 / .pi
    }

    static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: Vec3, s: Double) -> Vec3 { Vec3(a.x * s, a.y * s, a.z * s) }

    /// 列優先の 4×4 行列の位置
    static func position(of m: [Double]) -> Vec3 { Vec3(m[12], m[13], m[14]) }
    /// 列優先の 4×4 行列の向き（-Z）
    static func forward(of m: [Double]) -> Vec3 { Vec3(-m[8], -m[9], -m[10]).normalized }
    /// 行列で点を動かす
    static func transform(_ m: [Double], _ p: Vec3) -> Vec3 {
        Vec3(m[0] * p.x + m[4] * p.y + m[8] * p.z + m[12],
             m[1] * p.x + m[5] * p.y + m[9] * p.z + m[13],
             m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14])
    }
}

/// 回転の四元数（x, y, z, w）
struct Quat {
    var x, y, z, w: Double

    init(_ x: Double, _ y: Double, _ z: Double, _ w: Double) {
        let l = (x * x + y * y + z * z + w * w).squareRoot()
        if l > 0 {
            self.x = x / l
            self.y = y / l
            self.z = z / l
            self.w = w / l
        } else {
            self.x = 0
            self.y = 0
            self.z = 0
            self.w = 1
        }
    }

    init?(_ a: [Double]) {
        guard a.count == 4 else { return nil }
        self.init(a[0], a[1], a[2], a[3])
    }

    /// 列優先の 4×4 行列の回転の部分から
    init(matrix m: [Double]) {
        // 列ごとの長さで割って、大きさの成分を除く
        let c0 = Vec3(m[0], m[1], m[2]).normalized, c1 = Vec3(m[4], m[5], m[6]).normalized, c2 = Vec3(m[8], m[9], m[10]).normalized
        let (m00, m10, m20) = (c0.x, c0.y, c0.z)
        let (m01, m11, m21) = (c1.x, c1.y, c1.z)
        let (m02, m12, m22) = (c2.x, c2.y, c2.z)
        let trace = m00 + m11 + m22
        if trace > 0 {
            let s = (trace + 1).squareRoot() * 2
            self.init((m21 - m12) / s, (m02 - m20) / s, (m10 - m01) / s, s / 4)
        } else if m00 > m11 && m00 > m22 {
            let s = (1 + m00 - m11 - m22).squareRoot() * 2
            self.init(s / 4, (m01 + m10) / s, (m02 + m20) / s, (m21 - m12) / s)
        } else if m11 > m22 {
            let s = (1 + m11 - m00 - m22).squareRoot() * 2
            self.init((m01 + m10) / s, s / 4, (m12 + m21) / s, (m02 - m20) / s)
        } else {
            let s = (1 + m22 - m00 - m11).squareRoot() * 2
            self.init((m02 + m20) / s, (m12 + m21) / s, s / 4, (m10 - m01) / s)
        }
    }

    var array: [Double] { [x, y, z, w] }

    func rotate(_ v: Vec3) -> Vec3 {
        let u = Vec3(x, y, z)
        let t = u.cross(v) * 2
        return v + t * w + u.cross(t)
    }

    var forward: Vec3 { rotate(Vec3(0, 0, -1)) }

    /// 回転をつなぐ（a のあとに、a の座標で b）
    static func * (a: Quat, b: Quat) -> Quat {
        Quat(a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
             a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
             a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
             a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z)
    }
    var right: Vec3 { rotate(Vec3(1, 0, 0)) }
    var up: Vec3 { rotate(Vec3(0, 1, 0)) }

    /// 縦の軸のまわりに回す（度）
    static func yaw(_ deg: Double) -> Quat {
        let r = deg * .pi / 360
        return Quat(0, sin(r), 0, cos(r))
    }

    /// 向き（-Z をこの向きに）から作る。上は部屋の上にできるだけ合わせる
    static func looking(_ dir: Vec3) -> Quat {
        let f = dir.normalized
        let back = f * -1
        var right = Vec3(0, 1, 0).cross(back)
        if right.length < 1e-6 { right = Vec3(1, 0, 0) }
        right = right.normalized
        let up = back.cross(right)
        let m = [right.x, right.y, right.z, 0, up.x, up.y, up.z, 0, back.x, back.y, back.z, 0, 0, 0, 0, 1]
        return Quat(matrix: m)
    }
}
