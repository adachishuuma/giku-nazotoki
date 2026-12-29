import Foundation

/// JSON の値。部品を作る画面で、部品を種類ごとのコードなしに組み立てるのに使う。
public enum JSONValue: Codable, Equatable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        case .null: try c.encodeNil()
        }
    }

    public var string: String? { if case .string(let s) = self { s } else { nil } }
    public var number: Double? { if case .number(let n) = self { n } else { nil } }
    public var bool: Bool? { if case .bool(let b) = self { b } else { nil } }
    public var strings: [String] { if case .array(let a) = self { a.compactMap(\.string) } else { [] } }
    public var object: [String: JSONValue]? { if case .object(let o) = self { o } else { nil } }
    public var array: [JSONValue]? { if case .array(let a) = self { a } else { nil } }

    /// 部品（Trigger など）を JSON の値にする
    public static func from(_ value: some Encodable) -> [String: JSONValue] {
        guard let data = try? JSONEncoder().encode(value),
              let v = try? JSONDecoder().decode(JSONValue.self, from: data) else { return [:] }
        return v.object ?? [:]
    }

    /// JSON の値から部品を作る（引数が足りなければエラー）
    public static func build<T: Decodable>(_ type: T.Type, from object: [String: JSONValue]) throws -> T {
        try JSONDecoder().decode(T.self, from: JSONEncoder().encode(JSONValue.object(object)))
    }
}

/// 部品の種類
public enum PartFamily: String, Sendable, CaseIterable {
    case trigger, condition, memory, action

    public var label: String {
        switch self {
        case .trigger: "いつ"
        case .condition: "もし"
        case .memory: "記憶"
        case .action: "どうなる"
        }
    }
}

/// 部品の引数の種類（作る画面の入力欄を決める）
public enum FieldType: Sendable, Equatable {
    case place
    case places
    case item
    case items
    case question
    /// 小問かターン（solved）
    case questionOrTurn
    case turn
    case flag
    case counter
    case text
    /// 言葉の列（「、」で区切って書く）
    case words
    case number(ClosedRange<Double>)
    case integer(ClosedRange<Int>)
    case bool
    /// 値と表示名
    case choice([Choice])
    /// 出す物（アイテム・小問・形）
    case what
    /// 置き場所 → アイテム
    case slots
    /// 置き場所を順にタップ（記憶 sequence を簡単に作る）
    case tapSteps
    /// 物（M8）
    case thing
    /// 置き場所か物（視線の対象。M8）
    case placeOrThing
    /// 写っている物（置き場所と物から複数。M8）
    case shows
    /// 写真の絞り込み（M8）
    case photoFilter
    /// 写真の絞り込みの列（合わせる台。M8）
    case photoFilters
    /// あらかじめ撮った写真（M8）
    case preset

    public struct Choice: Sendable, Equatable, Hashable {
        public var value: String
        public var label: String
        public init(_ value: String, _ label: String) {
            self.value = value
            self.label = label
        }
    }
}

public struct PartField: Sendable, Equatable {
    public var key: String
    public var label: String
    public var type: FieldType
    public var optional: Bool

    public init(_ key: String, _ label: String, _ type: FieldType, optional: Bool = false) {
        self.key = key
        self.label = label
        self.type = type
        self.optional = optional
    }
}

/// 部品 1 つの説明。作る画面のメニューと、AI への説明に使う（rule-engine.md の表と同じ内容）。
public struct PartSpec: Sendable, Equatable, Identifiable {
    public var family: PartFamily
    public var kind: String
    /// メニューに出す日本語名
    public var name: String
    /// 説明文
    public var help: String
    public var fields: [PartField]

    public var id: String { "\(family.rawValue).\(kind)" }

    public init(_ family: PartFamily, _ kind: String, _ name: String, _ help: String, _ fields: [PartField] = []) {
        self.family = family
        self.kind = kind
        self.name = name
        self.help = help
        self.fields = fields
    }

    /// 最初の値（数は範囲の下限、選ぶものは最初の選択肢）
    public func draft(course: Course) -> [String: JSONValue] {
        var o: [String: JSONValue] = ["kind": .string(kind)]
        for f in fields where !f.optional {
            switch f.type {
            case .place:
                // そろう絵を選ぶ所は、そろう絵のある置き場所を先に出す
                let first = f.key == "art" ? course.places.first { $0.align != nil } ?? course.places.first : course.places.first
                o[f.key] = first.map { .string($0.id) } ?? .string("")
            case .item: o[f.key] = course.items.first.map { .string($0.id) } ?? .string("")
            case .question, .questionOrTurn:
                o[f.key] = course.turns.first?.questions.first.map { .string($0.id) } ?? .string("")
            case .turn: o[f.key] = course.turns.first.map { .string($0.id) } ?? .string("")
            case .flag: o[f.key] = course.flags.first.map { .string($0) } ?? .string("")
            case .counter: o[f.key] = course.counters.first.map { .string($0) } ?? .string("")
            case .text: o[f.key] = .string("")
            case .number(let r): o[f.key] = .number(max(r.lowerBound, min(1, r.upperBound)))
            case .integer(let r): o[f.key] = .number(Double(r.lowerBound))
            case .bool: o[f.key] = .bool(f.key == "value")
            case .choice(let cs): o[f.key] = .string(cs.first?.value ?? "")
            case .places, .items, .words: o[f.key] = .array([])
            case .what: o[f.key] = .object(["model": .string("box")])
            case .slots: o[f.key] = .object([:])
            case .tapSteps, .shows, .photoFilters: o[f.key] = .array([])
            case .thing: o[f.key] = course.allThings.first.map { .string($0.id) } ?? .string("")
            case .placeOrThing:
                o[f.key] = (course.allThings.first?.id ?? course.places.first?.id).map { .string($0) } ?? .string("")
            case .photoFilter: o[f.key] = .object([:])
            case .preset: o[f.key] = course.presetPhotos?.first.map { .string($0.id) } ?? .string("")
            }
        }
        return o
    }
}

public enum PartCatalog {
    static let compare: [FieldType.Choice] = [
        .init("eq", "等しい"), .init("ne", "等しくない"), .init("lt", "より小さい"),
        .init("le", "以下"), .init("gt", "より大きい"), .init("ge", "以上"),
    ]
    static let tilt: [FieldType.Choice] = [
        .init("forward", "前"), .init("back", "後ろ"), .init("left", "左"), .init("right", "右"), .init("faceDown", "裏返し"),
    ]
    static let textStyle: [FieldType.Choice] = [.init("plain", "ふつう"), .init("glow", "光る"), .init("handwritten", "手書き")]
    static let effects: [FieldType.Choice] = [.init("open", "開く"), .init("glow", "光る"), .init("sparkle", "きらきら"), .init("shake", "揺れる"), .init("blacklight", "紫の光（ブラックライト）")]
    static let scenes: [FieldType.Choice] = ClockScene.allCases.map { .init($0.rawValue, $0.label) }
    static let hourFields = [PartField("from", "何時から", .integer(RoomHours.range)), PartField("to", "何時まで", .integer(RoomHours.range))]
    static let haptics: [FieldType.Choice] = [.init("light", "軽く"), .init("success", "成功"), .init("error", "失敗")]
    /// アプリが用意した形
    public static let models: [FieldType.Choice] = [
        .init("box", "箱"), .init("envelope", "封筒"), .init("key", "鍵"), .init("card", "カード"), .init("chest", "宝箱"),
        .init("dusty", "ほこりをかぶった宝"), .init("switch", "あかりのスイッチ"),
        .init("ice", "氷"), .init("sundial", "日時計"), .init("calendar", "日めくりカレンダー"),
    ]
    static let visibilities: [FieldType.Choice] = ThingVisibility.allCases.map { .init($0.rawValue, $0.label) }
    static let motions: [FieldType.Choice] = ThingMotion.allCases.map { .init($0.rawValue, $0.label) }
    static let facings: [FieldType.Choice] = ThingFacing.allCases.map { .init($0.rawValue, $0.label) }
    static let moveTargets: [FieldType.Choice] = MoveTarget.allCases.map { .init($0.rawValue, $0.label) }

    public static let triggers: [PartSpec] = [
        PartSpec(.trigger, "start", "ゲームが始まった", "位置合わせが終わって遊び始めたとき"),
        PartSpec(.trigger, "tap", "物をタップした", "部屋の仮想の物をタップしたとき", [PartField("target", "物", .place)]),
        PartSpec(.trigger, "lookAt", "物を見つめた", "画面の真ん中で物を決めた秒数とらえたとき",
                 [PartField("target", "物", .place), PartField("seconds", "秒", .number(0.5...600))]),
        PartSpec(.trigger, "approach", "物に近づいた", "スマホが物から決めた距離まで近づいたとき",
                 [PartField("target", "物", .place), PartField("distance", "距離（m）", .number(0.1...10))]),
        PartSpec(.trigger, "peek", "覗き込んだ", "置き場所の見え方の条件を満たした瞬間（しゃがんで覗くなど）", [PartField("target", "物", .place)]),
        PartSpec(.trigger, "rub", "物をこすった", "物の上を指で往復したとき（1 往復＝1 回）",
                 [PartField("target", "物", .place), PartField("count", "何往復ごと", .integer(1...50))]),
        PartSpec(.trigger, "pinch", "2本指で広げた", "物を見ながら 2 本指で広げたとき", [PartField("target", "物", .place)]),
        PartSpec(.trigger, "trace", "指でなぞった", "物の上を決めた形になぞったとき",
                 [PartField("target", "物", .place), PartField("shape", "形", .text)]),
        PartSpec(.trigger, "shake", "スマホを振った", "スマホを振ったとき"),
        PartSpec(.trigger, "tilt", "スマホを傾けた", "スマホを決めた向きに傾けた・裏返したとき", [PartField("direction", "向き", .choice(tilt))]),
        PartSpec(.trigger, "combine", "持ち物を合わせた", "合わせる台で持ち物（写真も）を合わせたとき",
                 [PartField("items", "アイテム", .items), PartField("ordered", "順番も見る", .bool),
                  PartField("photos", "写真の条件", .photoFilters, optional: true)]),
        PartSpec(.trigger, "use", "持ち物を物に使った", "持ち物（写真も）を部屋の物へドラッグしたとき。写真を選べば、合う写真を使ったとき",
                 [PartField("item", "アイテム", .item, optional: true), PartField("target", "物", .placeOrThing),
                  PartField("photo", "使う写真", .photoFilter, optional: true)]),
        PartSpec(.trigger, "photo", "写真を撮った", "カメラで撮ったとき。何が写った・どこから・どのカメラ などで絞り込める",
                 [PartField("targets", "写っている物", .shows, optional: true), PartField("filter", "絞り込み", .photoFilter, optional: true)]),
        PartSpec(.trigger, "photoOpened", "写真を開いた", "写真の一覧で写真を開いた（拡大した）とき",
                 [PartField("filter", "どの写真", .photoFilter, optional: true), PartField("zoomed", "拡大したとき", .bool, optional: true)]),
        PartSpec(.trigger, "gazeStart", "見た瞬間", "物・置き場所を画面の真ん中でとらえた瞬間", [PartField("target", "物", .placeOrThing)]),
        PartSpec(.trigger, "gazeEnd", "目をそらした瞬間", "見ていた物・置き場所から目をそらした瞬間", [PartField("target", "物", .placeOrThing)]),
        PartSpec(.trigger, "unwatched", "〇秒見ていない", "物・置き場所を決めた秒だけ見ていないとき（続けて見ないと、その秒ごとに起きる。見ると数え直す）",
                 [PartField("target", "物", .placeOrThing), PartField("seconds", "秒", .number(0.5...600))]),
        PartSpec(.trigger, "aligned", "そろう絵がそろった", "そろう絵を、視点から撮ってそろえたとき", [PartField("art", "そろう絵", .place)]),
        PartSpec(.trigger, "speak", "言葉を唱えた", "拡声器を持って、決めた言葉を声に出したとき（どれか 1 つを言えばよい）。場所を決めたいときは「もし」に「見ている」を足す",
                 [PartField("words", "言葉（「、」で区切る）", .words)]),
        PartSpec(.trigger, "answer", "答えを入力した", "謎カードに答えを入れたとき（正解・まちがいで分けられる）",
                 [PartField("question", "小問", .questionOrTurn), PartField("correct", "正解のときだけ", .bool, optional: true)]),
        PartSpec(.trigger, "solved", "謎が解けた", "小問・ターンが解けたとき", [PartField("question", "小問・ターン", .questionOrTurn)]),
        PartSpec(.trigger, "itemGot", "アイテムを手に入れた", "アイテムを手に入れたとき", [PartField("item", "アイテム", .item)]),
        PartSpec(.trigger, "flagSet", "旗が立った", "旗が立ったとき", [PartField("flag", "旗", .flag)]),
        PartSpec(.trigger, "timer", "時間がたった", "決めた秒がたったとき。謎を選ぶとカードをはじめて開いた時から、ターンなら始まった時から、なしなら遊び始めから",
                 [PartField("seconds", "秒", .number(0.5...600)), PartField("from", "いつから", .questionOrTurn, optional: true)]),
        PartSpec(.trigger, "setClock", "時計を合わせた", "道具の時計を物に使い、針を決めた時間だけ進めたとき",
                 [PartField("target", "物の場所", .place), PartField("start", "はじめの時刻（時）", .integer(ClockSetting.startRange)),
                  PartField("hours", "何時間 進める", .integer(ClockSetting.hoursRange)), PartField("scene", "変わるもの", .choice(scenes))]),
        PartSpec(.trigger, "roomTime", "部屋の時刻を合わせた", "道具の時計で、部屋の時刻をこの範囲に合わせたとき（「時間で変わる部屋」を使うコースだけ）", hourFields),
    ]

    public static let conditions: [PartSpec] = [
        PartSpec(.condition, "has", "持っている", "アイテムを持っているとき", [PartField("item", "アイテム", .item)]),
        PartSpec(.condition, "notHas", "持っていない", "アイテムを持っていないとき", [PartField("item", "アイテム", .item)]),
        PartSpec(.condition, "flag", "旗が立っている", "旗が決めた状態のとき",
                 [PartField("flag", "旗", .flag), PartField("value", "立っている", .bool)]),
        PartSpec(.condition, "counter", "数を比べる", "数の記憶を決めた値と比べる",
                 [PartField("counter", "数", .counter), PartField("op", "比べ方", .choice(compare)), PartField("value", "値", .integer(0...999))]),
        PartSpec(.condition, "solved", "謎が解けている", "小問・ターンが解けているとき", [PartField("question", "小問・ターン", .questionOrTurn)]),
        PartSpec(.condition, "lookingAt", "物を見ている", "画面の真ん中で物をとらえているとき", [PartField("target", "物", .place)]),
        PartSpec(.condition, "near", "物の近くにいる", "スマホが物から決めた距離以内のとき",
                 [PartField("target", "物", .place), PartField("distance", "距離（m）", .number(0.1...10))]),
        PartSpec(.condition, "phoneHeight", "スマホの高さ", "スマホの高さ（床から）が範囲の中のとき。覗く＝低い位置",
                 [PartField("min", "下（m）", .number(0...3), optional: true), PartField("max", "上（m）", .number(0...3), optional: true)]),
        PartSpec(.condition, "inTurn", "このターンの間", "決めたターンを遊んでいる間", [PartField("turn", "ターン", .turn)]),
        PartSpec(.condition, "elapsed", "始めてからの時間", "遊び始めてからの秒を比べる",
                 [PartField("op", "比べ方", .choice(compare)), PartField("seconds", "秒", .number(0.5...600))]),
        PartSpec(.condition, "hasPhoto", "こんな写真を持っている", "絞り込みに合う写真を持っているとき",
                 [PartField("targets", "写っている物", .shows), PartField("filter", "絞り込み", .photoFilter, optional: true)]),
        PartSpec(.condition, "looking", "見ている", "今その物・置き場所を画面の真ん中で見ているとき", [PartField("target", "物", .placeOrThing)]),
        PartSpec(.condition, "outOfView", "視界の外", "今その物・置き場所が画面に入っていないとき（背を向けている）", [PartField("target", "物", .placeOrThing)]),
        PartSpec(.condition, "facing", "この方向を向いている", "今その物・置き場所の方向を向いているとき",
                 [PartField("target", "物", .placeOrThing), PartField("angle", "ずれ（°）", .number(5...90), optional: true)]),
        PartSpec(.condition, "watchingScreen", "画面を見ている", "遊ぶ人が画面を見ているとき（顔の向きが取れる機種だけ。ほかの機種では動きません）",
                 [PartField("value", "見ている", .bool)]),
        PartSpec(.condition, "fromViewpoint", "視点から撮った", "今撮った写真が、そろう絵の視点から撮られたとき",
                 [PartField("art", "そろう絵", .place), PartField("distance", "距離のずれ（m）", .number(0.1...1), optional: true),
                  PartField("angle", "向きのずれ（°）", .number(3...30), optional: true)]),
        PartSpec(.condition, "roomTime", "部屋の時刻", "部屋の時刻がこの範囲の間だけ（「時間で変わる部屋」を使うコースだけ）。18〜4 のように夜をまたいでもよい", hourFields),
    ]

    public static let memories: [PartSpec] = [
        PartSpec(.memory, "count", "決めた回数起きたら", "きっかけが n 回起きたら。途中経過で文字を少しずつ出せる", [PartField("n", "回数", .integer(1...50))]),
        PartSpec(.memory, "sequence", "決めた順番にタップしたら", "置き場所を決めた順番でタップしたら。まちがえたら最初から",
                 [PartField("steps", "順番", .tapSteps)]),
        PartSpec(.memory, "hold", "続けたら", "条件を満たしたまま決めた秒続いたら", [PartField("seconds", "秒", .number(0.5...600))]),
        PartSpec(.memory, "collect", "全部起こしたら", "決めた物を全部（順不同）起こしたら", [PartField("targets", "物", .places)]),
        PartSpec(.memory, "slots", "はめ込んだら", "決めた場所に決めたアイテムを全部置いたら", [PartField("slots", "場所とアイテム", .slots)]),
        PartSpec(.memory, "pattern", "並びが合ったら", "入力（タップした物など）の並びが一致したら", [PartField("pattern", "並び", .places)]),
    ]

    public static let actions: [PartSpec] = [
        PartSpec(.action, "show", "物を出す", "置き場所に仮想の物を出す",
                 [PartField("place", "場所", .place), PartField("what", "出す物", .what)]),
        PartSpec(.action, "hide", "物を消す", "置き場所に出している物を消す", [PartField("place", "場所", .place)]),
        PartSpec(.action, "showText", "文字を出す", "空間に文字を出す",
                 [PartField("text", "文字", .text), PartField("place", "場所", .place), PartField("style", "見た目", .choice(textStyle)),
                  PartField("seconds", "消えるまでの秒", .number(0.5...60), optional: true)]),
        PartSpec(.action, "reveal", "文字が少しずつ現れる", "記憶の途中経過に合わせて少しずつ現れる文字",
                 [PartField("text", "文字", .text), PartField("place", "場所", .place)]),
        PartSpec(.action, "magnify", "虫眼鏡の文字", "虫眼鏡で拡大したときだけ読める文字",
                 [PartField("text", "文字", .text), PartField("place", "場所", .place)]),
        PartSpec(.action, "give", "アイテムを渡す", "持ち物にアイテムを足す", [PartField("item", "アイテム", .item)]),
        PartSpec(.action, "take", "アイテムを取る", "持ち物からアイテムを取る", [PartField("item", "アイテム", .item)]),
        PartSpec(.action, "setFlag", "旗を立てる", "旗を立てる・下ろす", [PartField("flag", "旗", .flag), PartField("value", "立てる", .bool)]),
        PartSpec(.action, "addCounter", "数を足す", "数の記憶に足す", [PartField("counter", "数", .counter), PartField("value", "足す数", .integer(-99...99))]),
        PartSpec(.action, "solve", "小問を解けたことにする", "仕掛けの小問の答えを確定する", [PartField("question", "小問", .question)]),
        PartSpec(.action, "openQuestion", "謎カードを開く", "謎カードを開く（大謎など）", [PartField("question", "小問", .question)]),
        PartSpec(.action, "message", "お知らせを出す", "画面の上にお知らせを出す", [PartField("text", "文", .text)]),
        PartSpec(.action, "effect", "見た目の効果", "物を光らせる・開く など",
                 [PartField("effect", "効果", .choice(effects)), PartField("place", "場所", .place)]),
        PartSpec(.action, "sound", "効果音", "標準の効果音を鳴らす", [PartField("name", "音の名前", .text)]),
        PartSpec(.action, "haptic", "振動", "スマホを振動させる", [PartField("style", "振動", .choice(haptics))]),
        PartSpec(.action, "drawLines", "光る線でつなぐ", "置き場所を光る線でつなぐ",
                 [PartField("places", "場所", .places), PartField("close", "最後と最初もつなぐ", .bool)]),
        PartSpec(.action, "tagPhoto", "写真に意味を付ける", "撮った（そろった）写真に言葉を付ける。ほかのできごとなら最後の写真", [PartField("tag", "意味", .text)]),
        PartSpec(.action, "setVisibility", "写り方を変える", "物の写り方（画面だけ・写真だけ・内カメだけ など）を変える。「部屋にいない」で消える",
                 [PartField("thing", "物", .thing), PartField("visibility", "写り方", .choice(visibilities))]),
        PartSpec(.action, "moveThing", "物を動かす", "物を別の場所へ・決めた道を・遊ぶ人に近づける・離す",
                 [PartField("thing", "物", .thing), PartField("to", "どこへ", .choice(moveTargets)), PartField("places", "置き場所", .places, optional: true),
                  PartField("distance", "進む距離（m）", .number(0.1...10), optional: true), PartField("speed", "速さ（m/秒）", .number(0...3), optional: true),
                  PartField("loop", "繰り返す", .bool, optional: true)]),
        PartSpec(.action, "faceThing", "物の向きを変える", "物を遊ぶ人の方・ある置き場所の方へ向ける",
                 [PartField("thing", "物", .thing), PartField("facing", "向き", .choice(facings)), PartField("place", "向く置き場所", .place, optional: true)]),
        PartSpec(.action, "setMotion", "物の動き方を変える", "浮く・揺れる・点滅する・回る",
                 [PartField("thing", "物", .thing), PartField("motion", "動き方", .choice(motions))]),
        PartSpec(.action, "speak", "物がしゃべる", "物に吹き出しを出す（空にすると消す）", [PartField("thing", "物", .thing), PartField("text", "文", .text)]),
        PartSpec(.action, "holdThing", "物に持たせる", "物にアイテムや札を持たせる（両方空で手放す）",
                 [PartField("thing", "物", .thing), PartField("item", "アイテム", .item, optional: true), PartField("text", "札の文字", .text, optional: true)]),
        PartSpec(.action, "capture", "写真に閉じ込める", "今撮った写真に写っていた物が、部屋から消えて写真の中に入る",
                 [PartField("thing", "物（空なら写った物全部）", .thing, optional: true)]),
        PartSpec(.action, "release", "写真から放す", "使った写真に閉じ込めた物が、その場所に出てくる",
                 [PartField("place", "出す場所（空なら使った相手）", .place, optional: true)]),
        PartSpec(.action, "givePhoto", "写真を渡す", "あらかじめ撮った写真を遊ぶ人に渡す", [PartField("preset", "写真", .preset)]),
        PartSpec(.action, "clue", "手がかりを足す", "謎カードに手がかりを 1 つ足す",
                 [PartField("question", "小問", .question), PartField("text", "手がかり", .text)]),
        PartSpec(.action, "nextTurn", "次のターンへ", "次のターンへ進む"),
        PartSpec(.action, "clear", "脱出成功", "ゲームクリア"),
    ]

    public static func specs(_ family: PartFamily) -> [PartSpec] {
        switch family {
        case .trigger: triggers
        case .condition: conditions
        case .memory: memories
        case .action: actions
        }
    }

    public static func spec(_ family: PartFamily, _ kind: String) -> PartSpec? {
        specs(family).first { $0.kind == kind }
    }

    /// 部品を短い日本語の文にする（作る画面のカードに出す）
    public static func summary(_ object: [String: JSONValue], family: PartFamily, course: Course) -> String {
        let kind = object["kind"]?.string ?? ""
        guard let spec = spec(family, kind) else { return kind }
        let args = spec.fields.compactMap { f -> String? in
            guard let v = object[f.key] ?? (f.key == "question" ? object["turn"] : nil) else { return nil }
            // 部屋の時刻は「午前9時」「100年前」のように出す
            if kind == "roomTime", let n = v.number { return course.timeLabel(Int(n)) }
            return describe(v, f.type, course)
        }.filter { !$0.isEmpty }
        return args.isEmpty ? spec.name : "\(spec.name)（\(args.joined(separator: "・"))）"
    }

    static func describe(_ v: JSONValue, _ t: FieldType, _ course: Course) -> String {
        func label(_ id: String) -> String {
            course.place(id)?.label ?? course.thing(id)?.label ?? course.item(id)?.name ?? course.question(id)?.title
                ?? course.turn(id)?.title ?? course.presetPhoto(id)?.label ?? id
        }
        if case .photoFilter = t, let f = try? JSONValue.build(PhotoFilter.self, from: v.object ?? [:]) {
            return f.isEmpty ? "" : f.summary(course: course)
        }
        if case .photoFilters = t, let list = v.array {
            return list.compactMap { x -> String? in
                (try? JSONDecoder().decode(PhotoFilter.self, from: JSONEncoder().encode(x)))?.summary(course: course)
            }.joined(separator: " ＋ ")
        }
        switch v {
        case .string(let s):
            if case .choice(let cs) = t { return cs.first { $0.value == s }?.label ?? s }
            return label(s)
        case .number(let n): return n == n.rounded() ? String(Int(n)) : String(n)
        case .bool(let b): return b ? "はい" : "いいえ"
        case .array(let a):
            if case .words = t { return SpokenWords.usable(a.compactMap(\.string)).map { "「\($0)」" }.joined(separator: "か") }
            return a.map { x in
                if case .object(let o) = x, let target = o["target"]?.string { return label(target) }
                return x.string.map(label) ?? ""
            }.joined(separator: "→")
        case .object(let o):
            if case .what = t {
                if let i = o["item"]?.string { return label(i) }
                if let q = o["question"]?.string { return label(q) }
                if let m = o["model"]?.string { return models.first { $0.value == m }?.label ?? m }
            }
            return o.map { "\(label($0.key))=\($0.value.string.map(label) ?? "")" }.sorted().joined(separator: "、")
        case .null: return ""
        }
    }
}
