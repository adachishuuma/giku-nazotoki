import Foundation

// 部屋の時刻：部屋全体に「今の時刻」を 1 つ持たせ、道具の時計で変える（rule-engine.md「部屋の時刻」）。
// 時刻の代わりに「100年前・いま・100年後」のような時代にもできる（Course.eras。値は時代の番号）
// ・どの仕掛けにも「この時刻の間だけ」を付けられる（条件 roomTime）
// ・部屋に置いた物は、時刻ごとに姿が変わる（TimeProp。姿は作る人が決める）

/// 時刻の範囲（from 時から to 時まで。to も入る）。夜をまたいでもよい（例：18〜4）
public struct RoomHours: Codable, Equatable, Hashable, Sendable {
    public static let range = 0...23

    public var from: Int
    public var to: Int

    public init(_ from: Int, _ to: Int) {
        self.from = from
        self.to = to
    }

    public func contains(_ hour: Int) -> Bool {
        from <= to ? (from...to).contains(hour) : hour >= from || hour <= to
    }

    public var label: String {
        from == to ? ClockSetting.timeLabel(from) : "\(ClockSetting.timeLabel(from))〜\(ClockSetting.timeLabel(to))"
    }

    /// 24 時をまたいでも 0〜23 にそろえる
    public static func wrap(_ hour: Int) -> Int { ((hour % 24) + 24) % 24 }
}

extension DayPhase {
    /// 時刻に合わせた空の色（★仮：朝 5〜9 時・昼 10〜15 時・夕方 16〜18 時・ほかは夜）
    public static func at(hour: Int) -> DayPhase {
        switch RoomHours.wrap(hour) {
        case 5...9: .morning
        case 10...15: .noon
        case 16...18: .evening
        default: .night
        }
    }
}

// MARK: - 時刻で姿が変わる物

/// 物の姿 1 つ。from 時から、次の姿の時刻になるまで続く
public struct TimeLook: Codable, Equatable, Sendable {
    public var from: Int
    public var emoji: String
    /// 遊ぶ人がタップしたときに出ることば
    public var text: String
    /// この姿の間だけ、タップすると手に入るアイテム（なしも可）
    public var item: String?

    public init(from: Int, emoji: String, text: String = "", item: String? = nil) {
        self.from = from
        self.emoji = emoji
        self.text = text
        self.item = item
    }
}

/// 過去にしたことが未来に残る：決めた時間に決めたことをすると、そのあとは looks の姿に変わる（例：100年前の壁に字を書く）
public struct PropChange: Codable, Equatable, Sendable {
    /// できる時間
    public var hours: RoomHours
    /// 使うアイテム。nil ならタップするだけ
    public var item: String?
    /// 使ったアイテムがなくなるか
    public var takes: Bool
    /// したときに出ることば
    public var text: String
    /// したあとの姿の表
    public var looks: [TimeLook]

    public init(hours: RoomHours, item: String? = nil, takes: Bool = false, text: String, looks: [TimeLook]) {
        self.hours = hours
        self.item = item
        self.takes = takes
        self.text = text
        self.looks = looks
    }
}

/// 時刻で姿が変わる物（例：花びん。朝はつぼみ、昼は花、夜は枯れる）
public struct TimeProp: Codable, Equatable, Sendable, Identifiable {
    public static let maxLooks = 6

    public var id: String
    public var name: String
    public var place: String
    /// 時刻の早い順
    public var looks: [TimeLook]
    /// 過去にしたことが未来に残る変化（なしも可）
    public var change: PropChange?

    public init(id: String, name: String, place: String, looks: [TimeLook], change: PropChange? = nil) {
        self.id = id
        self.name = name
        self.place = place
        self.looks = looks
        self.change = change
    }

    /// 変化が起きたら立つ旗。謎の「出る条件」にも使える（例：扉が開いたら大謎が出る）
    public var flag: String { "\(Course.propPrefix)\(id)" }
}

/// 持ち物が、時間を変えると別の物になる（例：さびた箱が、昔にもどすと新品になって開く）
public struct ItemChange: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var item: String
    /// 部屋がこの時間のとき変わる
    public var hours: RoomHours
    public var into: String
    public var text: String

    public init(id: String, item: String, hours: RoomHours, into: String, text: String) {
        self.id = id
        self.item = item
        self.hours = hours
        self.into = into
        self.text = text
    }
}

/// 姿の表を読む。時刻は 24 時間でくり返し、時代はくり返さない
public struct LookTable: Sendable {
    let looks: [TimeLook]
    let count: Int
    let cyclic: Bool

    /// その時間の姿の番号。いちばん早い姿より前は、時刻なら前の夜から続く最後の姿、時代なら最初の姿
    public func index(at time: Int) -> Int? {
        let order = looks.indices.sorted { (looks[$0].from, $0) < (looks[$1].from, $1) }
        return order.last { looks[$0].from <= time } ?? (cyclic ? order.last : order.first)
    }

    /// i 番目の姿が続く時間。ほかの姿と始まりが同じで、出番がないなら nil
    public func hours(of i: Int) -> RoomHours? {
        let from = looks[i].from
        guard index(at: from) == i else { return nil }
        let others = looks.map(\.from).filter { $0 != from }
        if cyclic {
            let next = others.min { RoomHours.wrap($0 - from) < RoomHours.wrap($1 - from) }
            return RoomHours(from, RoomHours.wrap((next ?? from) - 1))
        }
        return RoomHours(others.contains { $0 < from } ? from : 0, (others.filter { $0 > from }.min() ?? count) - 1)
    }
}

// MARK: - 部屋の時間（時刻か、時代か）

extension Course {
    public static let eraCount = 2...6
    public static let eraChoices = [-1000, -500, -100, -50, -10, 0, 10, 50, 100, 500, 1000]
    public static let defaultEras = [-100, 0, 100]

    /// 部屋の時間に使える値。時刻なら 0〜23 時、時代なら eras の何番目か
    public var timeValues: Range<Int> { 0..<(eras.map { max($0.count, 1) } ?? 24) }

    func normalizeTime(_ t: Int) -> Int {
        eras == nil ? RoomHours.wrap(t) : min(max(t, 0), timeValues.upperBound - 1)
    }

    public static func eraLabel(_ years: Int) -> String { years == 0 ? "いま" : years < 0 ? "\(-years)年前" : "\(years)年後" }

    public func timeLabel(_ t: Int) -> String {
        guard let eras else { return ClockSetting.timeLabel(t) }
        return eras.indices.contains(t) ? Self.eraLabel(eras[t]) : "？"
    }

    public func timeLabel(_ r: RoomHours) -> String {
        r.from == r.to ? timeLabel(r.from) : "\(timeLabel(r.from))〜\(timeLabel(r.to))"
    }

    public func table(_ looks: [TimeLook]) -> LookTable { LookTable(looks: looks, count: timeValues.count, cyclic: eras == nil) }

    /// 時刻（nil）と時代を切り替える・時代を選び直す。「いま」はいつも入れる。付けてある時間の決まりは、近い時間に移す
    public mutating func setEras(_ years: [Int]?) {
        let old = eras
        let new = years.map { Array(Set($0 + [0]).sorted()) }
        guard let start = roomStart, new != old, new.map({ Self.eraCount.contains($0.count) }) ?? true else { return }
        let from: (Int) -> Int, to: (Int) -> Int
        switch (old, new) {
        case (nil, let new?):
            from = { min($0 * new.count / 24, new.count - 1) }
            to = from
            // 氷・日めくりなどは「何時間」で決まるので、時代では使えない
            for q in allQuestions where reveal(of: q.id)?.style == .clock { setReveal(nil, for: q.id) }
        case (let old?, nil):
            from = { $0 * 24 / old.count }
            to = { ($0 + 1) * 24 / old.count - 1 }
        case (let old?, let new?):
            from = { i in
                let year = old.indices.contains(i) ? old[i] : 0
                return new.indices.min { abs(new[$0] - year) < abs(new[$1] - year) }!
            }
            to = from
        default: return
        }
        func range(_ r: RoomHours) -> RoomHours {
            let a = from(r.from), b = to(r.to)
            return new != nil && a > b ? RoomHours(a, a) : RoomHours(a, b)
        }
        func looks(_ list: [TimeLook]) -> [TimeLook] {
            var seen = Set<Int>()
            return list.compactMap { l in
                var l = l
                l.from = from(l.from)
                return seen.insert(l.from).inserted ? l : nil
            }
        }
        func condition(_ c: Condition) -> Condition {
            switch c {
            case .roomTime(let r): .roomTime(range(r))
            case .not(let c): .not(condition(c))
            case .anyOf(let l): .anyOf(l.map(condition))
            default: c
            }
        }
        for i in gimmicks.indices {
            gimmicks[i].conditions = gimmicks[i].conditions.map(condition)
            if case .roomTime(let r) = gimmicks[i].trigger { gimmicks[i].trigger = .roomTime(range(r)) }
        }
        props = props?.map { p in
            var p = p
            p.looks = looks(p.looks)
            if let c = p.change {
                p.change?.hours = range(c.hours)
                p.change?.looks = looks(c.looks)
            }
            return p
        }
        itemChanges = itemChanges?.map { c in
            var c = c
            c.hours = range(c.hours)
            return c
        }
        eras = new
        roomStart = new.map { old == nil ? $0.firstIndex(of: 0)! : from(start) } ?? 8
        refreshReveals()
    }
}

extension Course {
    static let propPrefix = "prop:"
    static let itemChangePrefix = "turn:"

    public var timeProps: [TimeProp] { props ?? [] }

    /// 時刻で変わる物の仕掛けか（作る画面の「自分で組み立てた仕掛け」には出さない）
    public static func isPropGimmick(_ id: String) -> Bool { id.hasPrefix(propPrefix) || id.hasPrefix(itemChangePrefix) }

    /// 部屋の時刻を使うか決める。nil ならやめる（置いた物の表は残しておく）
    public mutating func setRoomStart(_ time: Int?) {
        roomStart = time.map(normalizeTime)
        refreshReveals()
    }

    /// 新しく足す物の、はじめの例
    public func exampleProp(id: String, place: String) -> TimeProp {
        guard let eras else {
            return TimeProp(id: id, name: "花びん", place: place, looks: [
                TimeLook(from: 6, emoji: "🌱", text: "小さな つぼみが ある"),
                TimeLook(from: 12, emoji: "🌻", text: "花が さいた！ 花びらに「3」と 書いてある"),
                TimeLook(from: 18, emoji: "🥀", text: "花が かれて しまった…"),
            ])
        }
        let last = [("🌱", "小さな 芽が 出ている"), ("🌳", "大きな 木に 育っている"), ("🪵", "木が たおれて いる")]
        return TimeProp(id: id, name: "木", place: place, looks: eras.indices.prefix(3).map { TimeLook(from: $0, emoji: last[$0].0, text: last[$0].1) })
    }

    public mutating func setProp(_ prop: TimeProp) {
        func fit(_ looks: [TimeLook]) -> [TimeLook] { Array(looks.sorted { $0.from < $1.from }.prefix(TimeProp.maxLooks)) }
        var prop = prop
        prop.looks = fit(prop.looks)
        if let c = prop.change { prop.change?.looks = fit(c.looks) }
        var list = timeProps
        if let i = list.firstIndex(where: { $0.id == prop.id }) { list[i] = prop } else { list.append(prop) }
        props = list
        refreshReveals()
    }

    /// 物を消す。置き場所も、ほかで使っていなければ消す
    public mutating func removeProp(_ id: String) {
        guard let p = timeProps.first(where: { $0.id == id }) else { return }
        props?.removeAll { $0.id == id }
        refreshReveals()
        if !isPlaceUsed(p.place) { places.removeAll { $0.id == p.place } }
    }

    /// 物の変化が起きたら出る謎
    public func question(shownBy prop: String) -> Question? {
        allQuestions.first { $0.appearsWhen == Self.propPrefix + prop }
    }

    /// 物の変化が起きたら出る謎を決める（nil ならなし）
    public mutating func setQuestion(_ question: String?, shownBy prop: String) {
        let flag = Self.propPrefix + prop
        for q in allQuestions where q.appearsWhen == flag { setAppearsWhen(nil, for: q.id) }
        guard let question, timeProps.contains(where: { $0.id == prop && $0.change != nil }) else { return }
        setReveal(nil, for: question)
        setAppearsWhen(flag, for: question)
    }

    public mutating func setItemChange(_ change: ItemChange) {
        var list = itemChanges ?? []
        if let i = list.firstIndex(where: { $0.id == change.id }) { list[i] = change } else { list.append(change) }
        itemChanges = list
        refreshReveals()
    }

    public mutating func removeItemChange(_ id: String) {
        itemChanges?.removeAll { $0.id == id }
        refreshReveals()
    }

    /// アイテムを、時刻で変わる物から拾えるか（持ち物の変化で手に入るのも入る）
    public func propGives(_ item: String) -> Bool {
        gimmicks.contains { Self.isPropGimmick($0.id) && $0.actions.contains(.give(item: item)) }
    }

    static func takeID(_ prop: String, _ look: Int, changed: Bool = false) -> String { "\(propPrefix)\(prop):\(changed ? "after" : "")\(look + 1):take" }

    /// 物から拾う・物を変える・持ち物が変わる仕掛けを、今の表に合わせて作り直す。なくなったアイテムは表から外す
    mutating func refreshProps() {
        gimmicks.removeAll { Self.isPropGimmick($0.id) }
        flags.removeAll { $0.hasPrefix(Self.propPrefix) }
        let ids = Set(items.map(\.id))
        func known(_ item: String?) -> String? { item.flatMap { ids.contains($0) ? $0 : nil } }
        props = props?.map { p in
            var p = p
            for i in p.looks.indices { p.looks[i].item = known(p.looks[i].item) }
            if var c = p.change {
                c.item = known(c.item)
                for i in c.looks.indices { c.looks[i].item = known(c.looks[i].item) }
                p.change = c
            }
            return p
        }
        itemChanges?.removeAll { known($0.item) == nil || known($0.into) == nil }
        guard roomStart != nil else { return }
        for p in timeProps where place(p.place) != nil {
            takes(from: p, looks: p.looks, changed: false)
            guard let c = p.change else { continue }
            flags.append(p.flag)
            var actions: [Action] = [.setFlag(flag: p.flag, value: true), .effect(effect: .sparkle, place: p.place)]
            if let item = c.item, c.takes { actions.append(.take(item: item)) }
            if !c.text.isEmpty { actions.append(.message(text: c.text)) }
            gimmicks.append(Gimmick(id: "\(p.flag):change", title: "\(p.name)が変わる",
                                    trigger: c.item.map { .use(item: $0, target: p.place) } ?? .tap(target: p.place),
                                    conditions: [.roomTime(c.hours)] + (c.item.map { [.has(item: $0)] } ?? []), actions: actions,
                                    hint: "「\(p.name)」を、いろいろな 時間に しらべてみよう"))
            takes(from: p, looks: c.looks, changed: true)
        }
        for c in itemChanges ?? [] {
            let actions: [Action] = [.take(item: c.item), .give(item: c.into)] + (c.text.isEmpty ? [] : [.message(text: c.text)])
            let name = item(c.item)?.name ?? ""
            // 持っているときに時間を変えた・その時間に手に入れた、のどちらでも変わる
            for (n, trigger) in [("set", Trigger.roomTime(c.hours)), ("got", .itemGot(item: c.item))] {
                gimmicks.append(Gimmick(id: "\(Self.itemChangePrefix)\(c.id):\(n)", title: "\(name)が変わる", trigger: trigger,
                                        conditions: [.has(item: c.item), .roomTime(c.hours)], actions: actions))
            }
        }
        // 変化をやめた物で出すことにしていた謎は、最初から出す
        for q in allQuestions {
            if let f = q.appearsWhen, f.hasPrefix(Self.propPrefix), !flags.contains(f) { setAppearsWhen(nil, for: q.id) }
        }
    }

    private mutating func takes(from p: TimeProp, looks: [TimeLook], changed: Bool) {
        let table = table(looks)
        for i in looks.indices {
            guard let item = looks[i].item, let hours = table.hours(of: i) else { continue }
            gimmicks.append(Gimmick(id: Self.takeID(p.id, i, changed: changed), title: "\(p.name)から\(self.item(item)?.name ?? "")を拾う", trigger: .tap(target: p.place),
                                    conditions: [.roomTime(hours)] + (p.change == nil ? [] : [.flag(flag: p.flag, value: changed)]),
                                    actions: [.give(item: item), .effect(effect: .sparkle, place: p.place)]))
        }
    }
}

// MARK: - 遊ぶとき

/// いまの時刻の、物の姿
public struct PropView: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var place: String
    public var emoji: String
    public var text: String
    /// まだ拾っていないアイテム
    public var item: String?
}

extension Engine {
    /// 部屋の今の時刻。部屋の時刻を使わないコースなら nil
    public func roomHour(in state: GameState) -> Int? {
        course.roomStart.map { state.roomHour ?? $0 }
    }

    /// 時刻で変わる物の、いまの姿
    public func props(in state: GameState) -> [PropView] {
        guard let hour = roomHour(in: state) else { return [] }
        return course.timeProps.compactMap { p in
            let changed = p.change != nil && state.flag(p.flag)
            let looks = changed ? p.change!.looks : p.looks
            guard course.place(p.place) != nil, let i = course.table(looks).index(at: hour) else { return nil }
            let l = looks[i]
            return PropView(id: p.id, name: p.name, place: p.place, emoji: l.emoji, text: l.text,
                            item: state.fired.contains(Course.takeID(p.id, i, changed: changed)) ? nil : l.item)
        }
    }

    /// この場所の仕掛けは、時刻さえ合えば動かせるか（いまの時刻がちがうだけか）
    public func waitsForTime(at place: String, in state: GameState) -> Bool {
        guard let hour = roomHour(in: state) else { return false }
        return course.gimmicks.contains { g in
            g.guide != nil && guidePlace(of: g) == place && isPending(g, in: state) && !g.conditions.allSatisfy { $0.holds(atRoomHour: hour) != false }
        }
    }
}

extension Condition {
    /// 部屋の時刻だけを見たとき、満たすか。時刻では決まらないなら nil
    func holds(atRoomHour hour: Int) -> Bool? {
        switch self {
        case .roomTime(let r): return r.contains(hour)
        case .not(let c): return c.holds(atRoomHour: hour).map { !$0 }
        case .anyOf(let list):
            let all = list.map { $0.holds(atRoomHour: hour) }
            if all.contains(true) { return true }
            return all.contains(nil) ? nil : list.isEmpty ? nil : false
        default: return nil
        }
    }

    var usesRoomTime: Bool {
        switch self {
        case .roomTime: true
        case .not(let c): c.usesRoomTime
        case .anyOf(let list): list.contains(where: \.usesRoomTime)
        default: false
        }
    }
}
