import Foundation

/// ルールエンジン（rule-engine.md）。
/// 「今の状態」と「できごと」を受け取り、「新しい状態」と「結果の列」を返すだけ。画面や AR には触らない。
/// 仕掛けはデータ（Course.gimmicks）を読んで動かす。仕掛けごとのコードは書かない。
public struct Engine: Sendable {
    public let course: Course
    /// 連鎖の上限（段）
    public static let maxChainDepth = 16
    /// 合わない使い方をこの回数したら、ゲームオーバー（人の判断：3 回）
    public static let maxWrongUses = 3

    public init(course: Course) {
        self.course = course
    }

    /// できごとを 1 つ処理する。
    public func process(_ event: Event, state: GameState, sensors: Sensors = Sensors()) -> EngineResult {
        var run = Run(course: course, state: state, sensors: sensors)
        run.execute(event)
        return EngineResult(state: run.state, outputs: run.outputs, log: run.log)
    }

    /// いま答えられる謎か（小問・ターン・大謎）
    public func isAvailable(_ id: String, in state: GameState) -> Bool {
        Run(course: course, state: state, sensors: Sensors()).isAvailable(id)
    }

    /// いま部屋や手元に出ている謎カード（解けたものも含む）。大謎が開いていれば最後に入る。
    public func availableQuestions(in state: GameState) -> [Question] {
        var list: [Question] = []
        for t in course.turns {
            for q in t.questions where isAvailable(q.id, in: state) {
                list.append(q)
            }
        }
        if isAvailable(course.finale.id, in: state) {
            list.append(course.finale.asQuestion)
        }
        return list
    }
}

/// できごと 1 つ分の処理（連鎖を含む）
struct Run {
    let course: Course
    var state: GameState
    let sensors: Sensors
    var outputs: [Output] = []
    var log: [String] = []
    private var queue: [(event: Event, depth: Int)] = []
    private var depth = 0
    /// このできごとで撮った写真（撮った・そろったできごとの間だけ）
    private(set) var currentPhoto: PhotoRecord?

    init(course: Course, state: GameState, sensors: Sensors) {
        self.course = course
        self.state = state
        self.sensors = sensors
    }

    // MARK: 流れ

    mutating func execute(_ first: Event) {
        if state.cleared {
            log.append("もう脱出しているので、できごと \(first.kind) は使わない")
            return
        }
        if state.gameOver == true {
            log.append("ゲームオーバーなので、できごと \(first.kind) は使わない")
            return
        }
        // 決めた秒が過ぎた文字は消しておく
        if let now = sensors.elapsed {
            state.visible.removeAll { $0.until.map { $0 <= now } ?? false }
        }
        let before = state
        defer { countWrongUse(first, before: before) }
        queue = [(first, 0)]
        var i = 0
        while i < queue.count {
            let item = queue[i]
            i += 1
            if item.depth > Engine.maxChainDepth {
                outputs.append(.chainLimitReached)
                log.append("連鎖が \(Engine.maxChainDepth) 段を超えたので止めた（できごと \(item.event.kind)）")
                return
            }
            depth = item.depth
            handle(item.event)
        }
    }

    /// 持っているアイテムを使ったのに、何も変わらなければ「合わない使い方」。決めた回数でゲームオーバー
    private mutating func countWrongUse(_ event: Event, before: GameState) {
        guard case .use(let item, _) = event, before.has(item), state == before else { return }
        // いつでも使える道具（空中ペン）は、何も起きなくても、まちがいに数えない
        if ToolKind(itemID: item)?.anytime == true { return }
        let count = (state.wrongUses ?? 0) + 1
        state.wrongUses = count
        outputs.append(.wrongUse(count: count, limit: Engine.maxWrongUses))
        if count >= Engine.maxWrongUses {
            state.gameOver = true
            outputs.append(.gameOver)
        }
    }

    private mutating func enqueue(_ event: Event) {
        queue.append((event, depth + 1))
    }

    private mutating func handle(_ event: Event) {
        var sensors = self.sensors
        var answerCorrect: Bool?

        // エンジンが自分で行う処理
        switch event {
        case .hintUsed:
            state.hintsUsed += 1
            return
        case .answer(let id, let text):
            guard let correct = judge(id: id, text: text) else { return }
            answerCorrect = correct
        case .use(let item, _):
            guard state.has(item) else {
                log.append("持っていないアイテム \(item) は使えない")
                return
            }
        case .combine(let items, let photos):
            guard !(items.isEmpty && photos.isEmpty), items.allSatisfy({ state.has($0) }) else {
                log.append("持っていないアイテムは合わせられない")
                return
            }
            guard photos.allSatisfy({ state.photo($0) != nil }) else {
                log.append("ない写真は合わせられない")
                return
            }
        case .photo(let shot):
            guard state.has(cameraItemID) else {
                log.append("カメラを持っていないので撮れない")
                return
            }
            takePhoto(shot, elapsed: sensors.elapsed)
        case .deletePhoto(let id):
            state.photos?.removeAll { $0.id == id }
            return
        default:
            break
        }

        // 仕掛けを定義の順に見て、結果を集める
        var pending: [(action: Action, gimmick: String, progress: Double?)] = []
        for g in course.gimmicks {
            if g.repeat == .once && state.fired.contains(g.id) { continue }
            guard let r = evaluate(g, event: event, correct: answerCorrect, sensors: sensors) else { continue }
            if r.fire {
                if g.repeat == .once { state.fired.append(g.id) }
                pending += g.actions.map { ($0, g.id, r.progress) }
            } else if let p = r.progress {
                // ★仮：途中経過では reveal だけを動かす（少しずつ現れる）
                pending += g.actions.filter { if case .reveal = $0 { true } else { false } }.map { ($0, g.id, p) }
            }
        }

        // 状態に反映する（新しいできごとは連鎖として後ろに並ぶ）
        for p in pending {
            apply(p.action, gimmick: p.gimmick, progress: p.progress)
        }
    }

    // MARK: 仕掛け 1 つの判定

    /// nil：関係ない／条件を満たさない。fire=false：記憶が途中。
    private mutating func evaluate(_ g: Gimmick, event: Event, correct: Bool?, sensors: Sensors)
        -> (fire: Bool, progress: Double?)?
    {
        // 1. きっかけが合うか（記憶によっては対象を記憶の側で見る）
        let relevant: Bool
        switch g.memory {
        case .sequence(let steps, _):
            relevant = steps.contains { $0.kind == event.kind }
        case .collect(let targets):
            relevant = event.target.map(targets.contains) == true
                && Self.matches(g.trigger, event, correct: correct, ignoringTarget: true)
        case .pattern:
            relevant = event.target != nil && Self.matches(g.trigger, event, correct: correct, ignoringTarget: true)
        case .slots(let map):
            if case .use(_, let target) = event, g.trigger.kind == "use" {
                relevant = map.keys.contains(target)
            } else {
                relevant = false
            }
        case .random:
            log.append("★未決：記憶 random はまだ動かない（\(g.id)）")
            return nil
        default:
            relevant = Self.matches(g.trigger, event, correct: correct, ignoringTarget: false,
                                    photo: currentPhoto, photos: state.allPhotos)
        }
        guard relevant else { return nil }

        // 2. 条件を全部満たすか
        guard g.conditions.allSatisfy({ check($0, sensors: sensors) }) else {
            if case .hold = g.memory { state.memoryState[g.id]?.since = nil }
            return nil
        }

        // 3. 記憶
        guard let memory = g.memory else { return (true, nil) }
        var ms = state.memoryState[g.id] ?? MemoryState()
        defer { state.memoryState[g.id] = ms }

        switch memory {
        case .count(let n):
            ms.count += 1
            let current = min(ms.count, n)
            outputs.append(.progress(gimmick: g.id, current: current, total: n))
            let progress = n > 0 ? Double(current) / Double(n) : 1
            if ms.count >= n {
                ms.count = 0
                return (true, 1)
            }
            return (false, progress)

        case .sequence(let steps, let resetOnMiss):
            if ms.step < steps.count, Self.matches(steps[ms.step], event, correct: correct, ignoringTarget: false) {
                ms.step += 1
            } else if resetOnMiss {
                ms.step = Self.matches(steps[0], event, correct: correct, ignoringTarget: false) ? 1 : 0
            }
            outputs.append(.progress(gimmick: g.id, current: ms.step, total: steps.count))
            if ms.step >= steps.count {
                ms.step = 0
                return (true, 1)
            }
            return (false, steps.isEmpty ? 1 : Double(ms.step) / Double(steps.count))

        case .hold(let seconds):
            guard let now = sensors.elapsed else {
                log.append("経過時間がないので hold を確かめられない（\(g.id)）")
                return nil
            }
            let since = ms.since ?? now
            ms.since = since
            if now - since >= seconds {
                ms.since = nil
                return (true, 1)
            }
            return (false, seconds > 0 ? (now - since) / seconds : 1)

        case .collect(let targets):
            if let t = event.target, !ms.collected.contains(t) { ms.collected.append(t) }
            let total = Set(targets).count
            let got = Set(ms.collected).intersection(targets).count
            outputs.append(.progress(gimmick: g.id, current: got, total: total))
            if got >= total {
                ms.collected = []
                return (true, 1)
            }
            return (false, total > 0 ? Double(got) / Double(total) : 1)

        case .slots(let map):
            if case .use(let item, let target) = event { ms.placed[target] = item }
            let ok = map.filter { ms.placed[$0.key] == $0.value }.count
            outputs.append(.progress(gimmick: g.id, current: ok, total: map.count))
            if ok >= map.count {
                ms.placed = [:]
                return (true, 1)
            }
            return (false, map.isEmpty ? 1 : Double(ok) / Double(map.count))

        case .pattern(let pattern):
            if let t = event.target { ms.inputs.append(t) }
            if ms.inputs.count > pattern.count { ms.inputs.removeFirst(ms.inputs.count - pattern.count) }
            if ms.inputs == pattern {
                ms.inputs = []
                return (true, 1)
            }
            return nil

        case .random:
            return nil
        }
    }

    /// きっかけとできごとが合うか。photo は撮った写真、photos は持っている写真（合わせる台の写真を探す）
    static func matches(_ t: Trigger, _ e: Event, correct: Bool?, ignoringTarget ig: Bool,
                        photo: PhotoRecord? = nil, photos: [PhotoRecord] = []) -> Bool {
        switch (t, e) {
        case (.start, .start), (.shake, .shake):
            return true
        case (.tap(let a), .tap(let b)), (.peek(let a), .peek(let b)), (.pinch(let a), .pinch(let b)):
            return ig || a == b
        case (.lookAt(let a, let s), .lookAt(let b, let es)):
            return (ig || a == b) && es >= s
        case (.approach(let a, let d), .approach(let b, let ed)):
            return (ig || a == b) && ed <= d
        case (.rub(let a, let n), .rub(let b, let en)):
            // ★仮：n 往復ごとに 1 回合う
            return (ig || a == b) && en > 0 && en % max(n, 1) == 0
        case (.trace(let a, let shape), .trace(let b, let es)):
            return (ig || a == b) && shape == es
        case (.tilt(let a), .tilt(let b)):
            return a == b
        case (.combine(let items, let ordered, let conds), .combine(let es, let pids)):
            guard ordered ? items == es : items.sorted() == es.sorted() else { return false }
            let records = pids.compactMap { id in photos.first { $0.id == id } }
            return records.count == pids.count && Self.photosMatch(records, conds, ordered: ordered)
        case (.photo(let targets), .photo):
            return photo?.shows(targets) ?? false
        case (.aligned(let a), .aligned(let b)):
            return a == b
        case (.use(let item, let a), .use(let ei, let b)):
            return item == ei && (ig || a == b)
        case (.answer(let q, let c), .answer(let id, _)):
            return q == id && (c == nil || c == correct)
        case (.solved(let st), .solved(let id)):
            return st.id == id
        case (.itemGot(let a), .itemGot(let b)):
            return a == b
        case (.flagSet(let a), .flagSet(let b)):
            return a == b
        default:
            return false
        }
    }

    /// 台の写真を、写真の条件に 1 枚ずつ割り当てられるか（数もちょうど同じ）
    static func photosMatch(_ records: [PhotoRecord], _ conds: [[String]], ordered: Bool) -> Bool {
        guard records.count == conds.count else { return false }
        if ordered { return zip(records, conds).allSatisfy { $0.shows($1) } }
        var used = Array(repeating: false, count: records.count)
        func assign(_ i: Int) -> Bool {
            if i == conds.count { return true }
            for j in records.indices where !used[j] && records[j].shows(conds[i]) {
                used[j] = true
                if assign(i + 1) { return true }
                used[j] = false
            }
            return false
        }
        return assign(0)
    }

    /// 条件を満たすか
    func check(_ c: Condition, sensors: Sensors) -> Bool {
        switch c {
        case .has(let item): state.has(item)
        case .notHas(let item): !state.has(item)
        case .flag(let f, let v): state.flag(f) == v
        case .counter(let name, let op, let v): op.compare(Double(state.counters[name] ?? 0), Double(v))
        case .solved(let t): state.isSolved(t.id)
        case .lookingAt(let t): sensors.lookingAt == t
        case .near(let t, let d): sensors.distances[t].map { $0 <= d } ?? false
        case .phoneHeight(let lo, let hi):
            sensors.phoneHeight.map { h in (lo.map { h >= $0 } ?? true) && (hi.map { h <= $0 } ?? true) } ?? false
        case .inTurn(let t): state.currentTurn == t
        case .elapsed(let op, let s): sensors.elapsed.map { op.compare($0, s) } ?? false
        case .hasPhoto(let targets): state.allPhotos.contains { $0.shows(targets) }
        case .fromViewpoint(let art, let dist, let angle):
            if let photo = currentPhoto, let place = course.place(art) {
                PhotoMath.isFromViewpoint(place, shot: photo.shot, distance: dist, angle: angle)
            } else {
                false
            }
        case .anyOf(let list): list.contains { check($0, sensors: sensors) }
        case .not(let inner): !check(inner, sensors: sensors)
        }
    }

    // MARK: 答え

    /// 正誤を返す。答えられない謎・解けている謎なら nil。
    private mutating func judge(id: String, text: String) -> Bool? {
        guard isAvailable(id) else {
            log.append("\(id) はまだ答えられない")
            return nil
        }
        if state.isSolved(id) {
            log.append("\(id) はもう解けている")
            return nil
        }
        let answers = course.turn(id)?.answers ?? course.question(id)?.answers ?? []
        let correct = Answers.isCorrect(text, answers: answers)
        outputs.append(.answerJudged(id: id, correct: correct))
        if correct {
            markSolved(id)
        } else {
            state.mistakes += 1
        }
        return correct
    }

    func isAvailable(_ id: String) -> Bool {
        let currentIndex = state.currentTurn.flatMap { cur in course.turns.firstIndex { $0.id == cur } }
            ?? course.turns.count
        if let t = course.turns.firstIndex(where: { $0.id == id }) {
            return t == currentIndex
        }
        if state.opened.contains(id) { return true }
        if id == course.finale.id {
            // ★仮：置き場所のある大謎は、全部のターンが終わったら出る。置き場所なしなら openQuestion で開くまで出さない
            let f = course.finale
            return state.currentTurn == nil && f.place != nil && appears(f.appearsWhen)
        }
        for (i, t) in course.turns.enumerated() {
            if let q = t.questions.first(where: { $0.id == id }) {
                return i <= currentIndex && appears(q.appearsWhen)
            }
        }
        return false
    }

    private func appears(_ flag: String?) -> Bool {
        flag.map { state.flag($0) } ?? true
    }

    private mutating func markSolved(_ id: String) {
        guard !state.isSolved(id) else { return }
        state.solved.append(id)
        outputs.append(.solved(id: id))
        enqueue(.solved(id: id))
        if let turn = course.turn(id) {
            for a in turn.onSolved { apply(a, gimmick: nil, progress: nil) }
        } else if id == course.finale.id {
            for a in course.finale.onSolved { apply(a, gimmick: nil, progress: nil) }
        }
    }

    // MARK: 写真

    /// 写真を記録し、そろう絵がそろったら aligned を続けて起こす（rule-engine.md「撮ったときの処理の順番」）
    private mutating func takePhoto(_ shot: PhotoShot, elapsed: Double?) {
        let serial = (state.photoSerial ?? 0) + 1
        state.photoSerial = serial
        let places = course.places.filter { $0.align == nil && PhotoMath.isVisible($0, in: shot) }.map(\.id)
        var items: [String] = []
        for entry in state.visible {
            if case .show(let p, .item(let i)) = entry.action, places.contains(p), !items.contains(i) { items.append(i) }
        }
        var record = PhotoRecord(id: "photo_\(serial)", takenAt: elapsed ?? 0, turn: state.currentTurn, shot: shot,
                                 places: places, items: items)
        var aligned: [String] = []
        for p in course.places where p.align != nil && PhotoMath.isFromViewpoint(p, shot: shot) {
            record.tags.append(PhotoRecord.alignTag(p.id))
            aligned.append(p.id)
        }
        state.photos = state.allPhotos + [record]
        currentPhoto = record
        for a in aligned { enqueue(.aligned(art: a)) }
    }

    // MARK: 反映

    private mutating func apply(_ action: Action, gimmick: String?, progress: Double?) {
        outputs.append(.action(action, gimmick: gimmick, progress: progress))
        switch action {
        case .show:
            state.visible.removeAll { $0.action == action }
            state.visible.append(VisibleEntry(action: action))
        case .hide(let place, let what):
            state.visible.removeAll { entry in
                guard entry.action.place == place else { return false }
                guard let what else { return true }
                if case .show(_, let w) = entry.action { return w == what }
                return false
            }
        case .reveal(let text, let place):
            state.visible.removeAll {
                if case .reveal(let t, let p) = $0.action { t == text && p == place } else { false }
            }
            state.visible.append(VisibleEntry(action: action, progress: progress))
        case .showText(_, _, _, let seconds):
            state.visible.removeAll { $0.action == action }
            state.visible.append(VisibleEntry(action: action, until: seconds.flatMap { s in sensors.elapsed.map { $0 + s } }))
        case .magnify, .drawLines:
            state.visible.removeAll { $0.action == action }
            state.visible.append(VisibleEntry(action: action))
        case .tagPhoto(let tag):
            let id = currentPhoto?.id ?? state.allPhotos.last?.id
            guard let id, let i = state.photos?.firstIndex(where: { $0.id == id }) else {
                log.append("写真がないので意味を付けられない")
                return
            }
            if !state.photos![i].tags.contains(tag) { state.photos![i].tags.append(tag) }
            if currentPhoto?.id == id { currentPhoto = state.photos![i] }
        case .give(let item):
            if !state.has(item) {
                state.inventory.append(item)
                enqueue(.itemGot(item: item))
            }
        case .take(let item):
            state.inventory.removeAll { $0 == item }
        case .setFlag(let flag, let value):
            let old = state.flag(flag)
            state.flags[flag] = value
            if value && !old { enqueue(.flagSet(flag: flag)) }
        case .addCounter(let name, let value):
            state.counters[name, default: 0] += value
        case .solve(let q):
            markSolved(q)
        case .openQuestion(let q):
            if !state.opened.contains(q) { state.opened.append(q) }
        case .nextTurn:
            guard let cur = state.currentTurn, let i = course.turns.firstIndex(where: { $0.id == cur }) else { return }
            state.currentTurn = i + 1 < course.turns.count ? course.turns[i + 1].id : nil
        case .clear:
            state.cleared = true
        case .message, .effect, .sound, .haptic:
            break
        }
    }
}
