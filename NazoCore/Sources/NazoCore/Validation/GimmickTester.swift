import Foundation

/// 作る画面の「試す」：仕掛け 1 つを、条件を満たした状態で今すぐ動かしてみる。
public enum GimmickTester {
    public struct Result: Equatable, Sendable {
        /// 動いたか
        public var fired: Bool
        public var outputs: [Output]
        public var log: [String]
    }

    public static func run(_ gimmick: Gimmick, in course: Course) -> Result {
        var c = course
        // ほかの仕掛けに邪魔されないよう、この仕掛けだけにする
        c.gimmicks = [gimmick]
        var g = gimmick
        g.repeat = .always
        c.gimmicks = [g]
        var state = GameState.initial(for: c)
        // 条件のうち、遊びの状態で決まるものを満たす
        func satisfy(_ cond: Condition) {
            switch cond {
            case .has(let i): if !state.inventory.contains(i) { state.inventory.append(i) }
            case .notHas(let i): state.inventory.removeAll { $0 == i }
            case .flag(let f, let v): state.flags[f] = v
            case .solved(let t): state.solved.append(t.id)
            case .inTurn(let t): state.currentTurn = t
            case .counter(let name, let op, let v):
                switch op {
                case .eq, .ge, .le: state.counters[name] = v
                case .gt, .ne: state.counters[name] = v + 1
                case .lt: state.counters[name] = v - 1
                }
            case .anyOf(let list): if let f = list.first { satisfy(f) }
            default: break
            }
        }
        g.conditions.forEach(satisfy)
        // 部屋の時刻を変えられるように、時計を持たせる
        if c.roomStart != nil, !state.has(ToolKind.clock.itemID) { state.inventory.append(ToolKind.clock.itemID) }
        // きっかけに要るアイテムを持たせる
        switch g.trigger {
        case .combine(let items, _, _): for i in items where !state.inventory.contains(i) { state.inventory.append(i) }
        case .use(let i, _, nil): if !state.inventory.contains(i) { state.inventory.append(i) }
        case .answer(let q, _):
            // 答えられるように、その謎のターンにする
            if let t = c.turn(containing: q) { state.currentTurn = t.id }
            if let f = c.question(q)?.appearsWhen { state.flags[f] = true }
        case .timer(_, let from?):
            // カードを開けるように、その謎を出しておく
            if c.turn(from) != nil { state.currentTurn = from; state.times = [from: 0] } else { state.opened.append(from) }
        default: break
        }
        // 写真が要るなら、カメラを持たせる
        if g.trigger.photoFilter != nil || g.trigger.kind == "aligned" { state.inventory.append(cameraItemID) }
        if case .slots(let m) = g.memory { for i in m.values where !state.inventory.contains(i) { state.inventory.append(i) } }

        let engine = Engine(course: c)
        let r = Reachability(course: c)
        var outputs: [Output] = []
        var log: [String] = []
        var fired = false
        guard let macro = r.moves(in: state).last else { return Result(fired: false, outputs: [], log: []) }
        for (e, sensors) in macro {
            var e = e
            // answer のきっかけは、正解の指定に合わせて入力を変える
            if case .answer(let q, let correct) = g.trigger {
                let official = c.turn(q)?.answers.first ?? c.question(q)?.answers.first ?? ""
                e = .answer(id: q, text: correct == false ? "\u{1}" : official)
            }
            let res = engine.process(e, state: state, sensors: sensors)
            state = res.state
            outputs += res.outputs
            log += res.log
            if res.outputs.contains(where: { if case .action(_, let gid, let p) = $0 { gid == g.id && (p == nil || p == 1) } else { false } }) {
                fired = true
            }
        }
        return Result(fired: fired, outputs: outputs, log: log)
    }
}
