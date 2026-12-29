import Foundation

/// いま操作したら何か起きる置き場所。謎が近くに並んでいるとき、終わった謎ではなく、こちらを選ぶために使う
public struct PlaceTargets: Equatable, Sendable {
    /// まだ解いていない謎カードが出ている
    public var cards: Set<String> = []
    /// タップで仕掛けが動く
    public var tapGimmicks: Set<String> = []
    /// 今は動かせないが、なぞめいたことばを返す
    public var hints: Set<String> = []
    public var look: Set<String> = []
    public var rub: Set<String> = []
    /// 見つめると動く場所 → 見つめる秒数（いちばん短いもの）。画面で「あと少し」を見せるのに使う
    public var lookSeconds: [String: Double] = [:]
    /// 近づくと動く場所 → 近づく距離（m、いちばん遠いもの）
    public var approachDistance: [String: Double] = [:]

    public var tap: Set<String> { cards.union(tapGimmicks) }

    public init() {}
}

extension Engine {
    public func targets(in state: GameState) -> PlaceTargets {
        var t = PlaceTargets()
        guard !state.cleared else { return t }
        t.cards = Set(availableQuestions(in: state).filter { !state.isSolved($0.id) }.compactMap(\.place))
        t.hints = Set(guides(in: state).map(\.place) + props(in: state).map(\.place))
        for g in course.gimmicks where isReady(g, in: state) {
            t.tapGimmicks.formUnion(places(of: g, kind: "tap", in: state))
            t.rub.formUnion(places(of: g, kind: "rub", in: state))
            // 拡大も「見ている物」に対して行う
            for kind in ["lookAt", "pinch"] { t.look.formUnion(places(of: g, kind: kind, in: state)) }
            for case .lookingAt(let p) in g.conditions { t.look.insert(p) }
            for (trigger, place) in waiting(g, in: state) {
                switch trigger {
                case .lookAt(_, let s): t.lookSeconds[place] = min(t.lookSeconds[place] ?? s, s)
                case .approach(_, let d): t.approachDistance[place] = max(t.approachDistance[place] ?? d, d)
                default: break
                }
            }
        }
        for e in state.visible { if case .magnify(_, let p) = e.action { t.look.insert(p) } }
        return t
    }

    /// そのアイテムを使うと仕掛けが動く場所。anyTime なら、部屋の時刻がちがう場所も入れる
    public func useTargets(of item: String, in state: GameState, anyTime: Bool = false) -> Set<String> {
        guard !state.cleared else { return [] }
        return course.gimmicks.filter { isReady($0, in: state, anyTime: anyTime) }.reduce(into: []) { set, g in
            if case .slots(let map) = g.memory {
                set.formUnion(map.keys.filter { map[$0] == item })
            } else if case .sequence(let steps, _)? = g.memory {
                for case .use(item, let p, nil) in steps { set.insert(p) }
            } else if case .use(let i, let p, let f) = g.trigger, f.map({ f in state.photo(item).map { f.matches($0, course: course) } ?? false }) ?? (i == item) {
                set.insert(p)
            } else if case .setClock(let p, _, _, _) = g.trigger, item == ToolKind.clock.itemID {
                set.insert(p)
            }
        }
    }

    /// まだ終わっていなくて、持ち物も話の進みも足りている（見る向きや距離は、その場で変わるので数えない）
    private func isReady(_ g: Gimmick, in state: GameState, anyTime: Bool = false) -> Bool {
        let hour = anyTime ? nil : roomHour(in: state)
        return isPending(g, in: state) && g.conditions.allSatisfy { c in
            switch c {
            case .has, .notHas: Run(course: course, state: state, sensors: Sensors()).check(c, sensors: Sensors())
            default: hour.map { c.holds(atRoomHour: $0) != false } ?? true
            }
        }
    }

    /// 待っているきっかけと、その場所の組。順番の記憶はそれぞれの段を、集める・模様の記憶はきっかけを、残りの場所ごとに
    private func waiting(_ g: Gimmick, in state: GameState) -> [(Trigger, String)] {
        if case .sequence(let steps, _) = g.memory {
            return steps.compactMap { step in step.target.map { (step, $0) } }
        }
        return places(of: g, kind: g.trigger.kind, in: state).map { (g.trigger, $0) }
    }

    /// kind の操作を待っている場所。集める・順番などの記憶があれば、記憶の側の対象も入る
    private func places(of g: Gimmick, kind: String, in state: GameState) -> [String] {
        switch g.memory {
        case .sequence(let steps, _):
            return steps.filter { $0.kind == kind }.compactMap(\.target)
        case .collect(let targets) where g.trigger.kind == kind:
            let got = state.memoryState[g.id]?.collected ?? []
            return targets.filter { !got.contains($0) }
        case .pattern(let pattern) where g.trigger.kind == kind:
            return pattern
        default:
            return g.trigger.kind == kind ? [g.trigger.target].compactMap { $0 } : []
        }
    }
}

/// 重なったり近くに並んだりした置き場所から、1 つを選ぶ
public enum PlacePicker {
    /// 指の下の物（direct：手前から）と、指の近くの物（near：近い順）から選ぶ。
    /// 反応する物 → ことばを返す物 → その他。ただし、指の下の物が何か返すなら、近くの物より先にする
    public static func pick(direct: [String], near: [String], now: Set<String>, hints: Set<String> = []) -> String? {
        direct.first(where: now.contains) ?? direct.first(where: hints.contains)
            ?? near.first(where: now.contains) ?? near.first(where: hints.contains)
            ?? direct.first ?? near.first
    }

    /// ほとんど同じ所に重なった物は、選ぶたびに順番に回す（後ろの物も選べるように）
    public static func next(after current: String, in overlapping: Set<String>) -> String {
        let list = overlapping.union([current]).sorted()
        return list[(list.firstIndex(of: current)! + 1) % list.count]
    }

    /// 画面の真ん中に近い物から、見ている物を選ぶ。反応する物を先にする。
    /// 角度の差が小さい間は今の物のままにする（近い 2 つの間で行き来して、見ている時間が 0 に戻らないように）
    public static func look(angles: [String: Double], now: Set<String>, current: String?, keepWithin: Double) -> String? {
        let ready = angles.filter { now.contains($0.key) }
        let list = ready.isEmpty ? angles : ready
        guard let best = list.min(by: { ($0.value, $0.key) < ($1.value, $1.key) }) else { return nil }
        if let current, let a = list[current], a - best.value < keepWithin { return current }
        return best.key
    }
}
