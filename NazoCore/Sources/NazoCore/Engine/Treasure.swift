import Foundation

// MARK: - 仕掛けの場所に出すことば

/// いま場所に吹き出しを出しておく仕掛けと、そのなぞめいたことば
public struct GimmickGuide: Equatable, Sendable {
    public var gimmick: String
    public var place: String
    public var text: String
}

extension Engine {
    /// まだ動いていない仕掛けのうち、もう動かせる段階のもの。持ち物が足りない・見ていないだけなら出す（何をすればよいかを伝えるため）
    public func guides(in state: GameState) -> [GimmickGuide] {
        guard !state.cleared else { return [] }
        return course.gimmicks.compactMap { g in
            guard let text = g.guide?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
                  let place = guidePlace(of: g), isPending(g, in: state) else { return nil }
            return GimmickGuide(gimmick: g.id, place: place, text: text)
        }
    }

    /// まだ動いていなくて、もう動かせる段階の仕掛けか
    func isPending(_ g: Gimmick, in state: GameState) -> Bool {
        if state.fired.contains(g.id) { return false }
        // 「何度でも動く」仕掛けは動いた印が残らないので、出す物がもう出ていれば動いたとみなす
        if g.repeat == .always, state.visible.contains(where: { g.actions.contains($0.action) }) { return false }
        // 答えを出す仕掛けなら、その謎が出ている間だけ
        let linked = course.allQuestions.filter { $0.gimmick == g.id || g.actions.contains(.solve(question: $0.id)) }
        if !linked.isEmpty, !linked.contains(where: { isAvailable($0.id, in: state) && !state.isSolved($0.id) }) { return false }
        return !g.conditions.contains { isTooEarly($0, state) }
    }

    /// 仕掛けの場所：きっかけの対象。なければ、結果を出す場所
    func guidePlace(of g: Gimmick) -> String? {
        ([g.trigger.target] + g.actions.map(\.place)).compactMap { $0 }.first { course.place($0) != nil }
    }

    /// 話の進みがまだ足りない条件か（持ち物・見る向きなど、その場でどうにかする条件は数えない）
    private func isTooEarly(_ c: Condition, _ state: GameState) -> Bool {
        switch c {
        case .flag, .solved, .inTurn, .counter:
            !Run(course: course, state: state, sensors: Sensors()).check(c, sensors: Sensors())
        case .anyOf(let list): !list.isEmpty && list.allSatisfy { isTooEarly($0, state) }
        case .not(let inner):
            switch inner {
            case .flag, .solved, .inTurn, .counter: !Run(course: course, state: state, sensors: Sensors()).check(c, sensors: Sensors())
            default: false
            }
        default: false
        }
    }
}

// MARK: - 宝の地図

/// 地図の印 1 つ。解くほど霧が晴れていく
public struct MapSpot: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable { case question, gate, finale }
    public enum Status: Equatable, Sendable {
        /// まだ霧の中（前のターンが終わっていない）
        case fog
        /// 仕掛けの場所だけ分かる（仕掛けを動かすと謎が出る）
        case gimmick
        /// 謎が部屋に出ている（場所は自分で探す）・合言葉を入れられる
        case open
        case solved
    }

    public var id: String
    public var kind: Kind
    public var status: Status
    public var title: String
    /// 場所の名前。仕掛けの場所と、解き終わった場所だけ見せる（探す楽しみを残すため）
    public var placeLabel: String?
    /// 仕掛けのなぞめいたことばと、ヒントを開いたときだけ見せるやり方
    public var guide: String?
    public var hint: String?
}

extension Engine {
    /// 地図の印（遊ぶ順）：小問 → ターンの合言葉 → … → 大謎
    public func mapSpots(in state: GameState) -> [MapSpot] {
        let current = state.currentTurn.flatMap { cur in course.turns.firstIndex { $0.id == cur } } ?? course.turns.count
        /// 部屋の時刻の決まりがあれば、いつかも伝える
        func hint(_ g: Gimmick?) -> String? {
            guard course.roomStart != nil, let hours = g?.conditions.compactMap({ if case .roomTime(let r) = $0 { r } else { nil } }).first else { return g?.hint }
            return [g?.hint ?? "", "（部屋の時間が「\(course.timeLabel(hours))」のときだけ）"].joined()
        }
        func spot(_ q: Question, kind: MapSpot.Kind, reached: Bool) -> MapSpot {
            if state.isSolved(q.id) {
                return MapSpot(id: q.id, kind: kind, status: .solved, title: q.title, placeLabel: label(q.place))
            }
            if isAvailable(q.id, in: state) { return MapSpot(id: q.id, kind: kind, status: .open, title: q.title) }
            guard reached else { return MapSpot(id: q.id, kind: kind, status: .fog, title: "？？？") }
            let g = revealer(of: q)
            return MapSpot(id: q.id, kind: kind, status: .gimmick, title: q.title, placeLabel: label(g.flatMap(guidePlace) ?? q.place),
                           guide: g?.guide, hint: hint(g))
        }
        var list: [MapSpot] = []
        for (i, t) in course.turns.enumerated() {
            list += t.questions.map { spot($0, kind: .question, reached: i <= current) }
            list.append(MapSpot(id: t.id, kind: .gate, status: state.isSolved(t.id) ? .solved : i == current ? .open : .fog,
                                // ヒントの言葉のターンでは、並べた言葉は答えではないので「答え」と呼ぶ
                                title: i <= current ? (t.clue == nil ? "\(t.title)の合言葉" : "\(t.title)の答え") : "？？？"))
        }
        list.append(spot(course.finale.asQuestion, kind: .finale, reached: state.currentTurn == nil))
        return list
    }

    /// 謎を部屋に出す仕掛け
    private func revealer(of q: Question) -> Gimmick? {
        course.gimmicks.first { g in
            g.actions.contains(.openQuestion(question: q.id)) || q.appearsWhen.map { g.actions.contains(.setFlag(flag: $0, value: true)) } ?? false
        }
    }

    /// 次にやること：今のターンで、いま進められるいちばん前の印（小問 → ターンの答え → 大謎）。脱出したら nil。
    /// 前の謎が解けないと動かせない仕掛け（カギがまだない宝箱など）は後に回し、行き止まりを案内しない
    public func nextStep(in state: GameState) -> MapSpot? {
        guard !state.cleared else { return nil }
        let left = mapSpots(in: state).filter { $0.status == .open || $0.status == .gimmick }
        return left.first { $0.status == .open && $0.kind == .question || $0.status == .gimmick && canReveal($0.id, in: state) }
            ?? left.first
    }

    /// 謎を出す仕掛けを、いま動かせるか（話の進みと持ち物が足りているか）
    private func canReveal(_ id: String, in state: GameState) -> Bool {
        guard let q = course.allQuestions.first(where: { $0.id == id }), let g = revealer(of: q), isPending(g, in: state) else { return false }
        if case .use(let item, _, _) = g.trigger, !state.has(item) { return false }
        return g.conditions.allSatisfy { if case .has(let item) = $0 { state.has(item) } else { true } }
    }

    /// 謎を出すのに、集めた物を合成台で合わせて作る物（カギなど）が要るときのヒント。要らなければ nil。
    /// 答えは言い切らず、台に置いてみたくなるように書く
    public func combineHint(for question: String) -> String? {
        guard let q = course.allQuestions.first(where: { $0.id == question }), let g = revealer(of: q) else { return nil }
        var needed = g.conditions.compactMap { if case .has(let item) = $0 { item } else { nil } }
        if case .use(let item, _, _) = g.trigger { needed.append(item) }
        let made = needed.first { item in
            course.gimmicks.contains {
                if case .combine(let items, _, _) = $0.trigger { items.count > 1 && $0.actions.contains(.give(item: item)) } else { false }
            }
        }
        guard let made else { return nil }
        let name = course.item(made)?.name ?? ""
        return name.contains("カギ") || name.contains("鍵") ? "カギのかけらを 合成台に 置くと…？" : "集めた物を 合成台に 置くと…？"
    }

    private func label(_ place: String?) -> String? { place.flatMap { course.place($0)?.label } }
}

// MARK: - 宝石

/// 謎を解くともらえる宝石。下ほど豪華
public enum Gem: Int, CaseIterable, Sendable {
    case crystal, amethyst, sapphire, emerald, ruby, diamond

    /// total 問のうち、solved 問目に解いた謎でもらえる宝石（★仮：数に合わせて水晶〜ルビー、最後の 1 つはダイヤモンド）
    public static func reward(solved: Int, of total: Int) -> Gem {
        guard solved < total else { return .diamond }
        return Gem(rawValue: max(solved - 1, 0) * 5 / max(total - 1, 1)) ?? .crystal
    }
}

public struct EarnedGem: Equatable, Sendable, Identifiable {
    /// 解いた謎の ID
    public var id: String
    public var gem: Gem
}

extension Engine {
    /// もらった宝石（解いた順）。大謎はいつもダイヤモンド
    public func gems(in state: GameState) -> [EarnedGem] {
        let ids = Set(course.allQuestions.map(\.id))
        return state.solved.filter { ids.contains($0) }.enumerated().map { i, id in
            EarnedGem(id: id, gem: id == course.finale.id ? .diamond : min(.reward(solved: i + 1, of: ids.count), .ruby))
        }
    }
}

extension Gem: Comparable {
    public static func < (a: Gem, b: Gem) -> Bool { a.rawValue < b.rawValue }
}
