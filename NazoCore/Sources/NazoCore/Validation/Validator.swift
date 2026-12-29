import Foundation

/// 検証の結果 1 つ
public struct ValidationIssue: Equatable, Sendable, Identifiable, Hashable {
    public enum Severity: String, Sendable, Hashable {
        /// 遊べない
        case error
        /// 遊べるが怪しい
        case warning
    }

    /// どこの問題か（作る画面で該当カードへ飛ぶのに使う）
    public enum Location: Equatable, Sendable, Hashable {
        case course
        case place(String)
        case item(String)
        case turn(String)
        case question(String)
        case finale
        case gimmick(String)
    }

    public var severity: Severity
    public var location: Location
    public var message: String

    public var id: String { "\(severity)|\(location)|\(message)" }

    public init(_ severity: Severity, _ location: Location, _ message: String) {
        self.severity = severity
        self.location = location
        self.message = message
    }
}

public struct ValidationReport: Equatable, Sendable {
    public var issues: [ValidationIssue]

    public init(issues: [ValidationIssue]) {
        self.issues = issues
    }
    public var errors: [ValidationIssue] { issues.filter { $0.severity == .error } }
    public var warnings: [ValidationIssue] { issues.filter { $0.severity == .warning } }
    /// エラーがなければ遊べる
    public var isPlayable: Bool { errors.isEmpty }
}

/// コースのチェック（validator.md）。保存するとき・遊ぶ前・AI の出力を取り込むときに通す。
public enum Validator {
    public static let countRange = 1.0...50.0
    public static let secondsRange = 0.5...600.0
    public static let distanceRange = 0.1...10.0
    public static let angleRange = 1.0...180.0
    /// 詰みのチェックで広げる状態の上限
    public static let maxStates = 10_000

    public static func validate(_ course: Course) -> ValidationReport {
        var v = Checker(course: course)
        v.run()
        return ValidationReport(issues: v.issues)
    }
}

// MARK: - 中身

private struct Checker {
    let course: Course
    var issues: [ValidationIssue] = []

    let placeIDs: Set<String>
    let itemIDs: Set<String>
    let questionIDs: Set<String>
    let turnIDs: Set<String>
    let gimmickIDs: Set<String>
    let flagIDs: Set<String>
    let counterIDs: Set<String>

    init(course: Course) {
        self.course = course
        placeIDs = Set(course.places.map(\.id))
        itemIDs = Set(course.items.map(\.id))
        questionIDs = Set(course.turns.flatMap { $0.questions.map(\.id) } + [course.finale.id])
        turnIDs = Set(course.turns.map(\.id))
        gimmickIDs = Set(course.gimmicks.map(\.id))
        flagIDs = Set(course.flags)
        counterIDs = Set(course.counters)
    }

    mutating func error(_ loc: ValidationIssue.Location, _ msg: String) {
        issues.append(ValidationIssue(.error, loc, msg))
    }

    mutating func warn(_ loc: ValidationIssue.Location, _ msg: String) {
        issues.append(ValidationIssue(.warning, loc, msg))
    }

    func name(_ loc: ValidationIssue.Location) -> String {
        switch loc {
        case .course: "コース"
        case .place(let id): "置き場所「\(course.place(id)?.label ?? id)」"
        case .item(let id): "アイテム「\(course.item(id)?.name ?? id)」"
        case .turn(let id): "ターン「\(course.turn(id)?.title ?? id)」"
        case .question(let id): "小問「\(course.question(id)?.title ?? id)」"
        case .finale: "大謎"
        case .gimmick(let id): "仕掛け「\(course.gimmick(id)?.title ?? id)」"
        }
    }

    func questionLocation(_ id: String) -> ValidationIssue.Location {
        id == course.finale.id ? .finale : .question(id)
    }

    mutating func run() {
        checkIDs()
        checkReferencesAndRanges()
        checkJoins()
        checkGimmickQuestions()
        checkLoops()
        checkWarnings()
        // ID やつなぎ方が壊れていると、通しの確かめは意味がない
        if issues.allSatisfy({ $0.severity == .warning }) {
            checkSolvable()
        }
    }

    // MARK: 1. ID

    mutating func checkIDs() {
        func dupes(_ ids: [String]) -> [String] {
            var seen = Set<String>(), out: [String] = []
            for id in ids where !seen.insert(id).inserted && !out.contains(id) { out.append(id) }
            return out
        }
        for id in dupes(course.places.map(\.id)) { error(.place(id), "置き場所の ID「\(id)」が重なっています") }
        for id in dupes(course.items.map(\.id)) { error(.item(id), "アイテムの ID「\(id)」が重なっています") }
        for id in dupes(course.gimmicks.map(\.id)) { error(.gimmick(id), "仕掛けの ID「\(id)」が重なっています") }
        for id in dupes(course.flags) { error(.course, "旗「\(id)」が重なっています") }
        for id in dupes(course.counters) { error(.course, "数の記憶「\(id)」が重なっています") }
        // 小問・ターン・大謎は、答えを入力するときに同じ ID の並びで探すので、まとめて重ならないようにする
        let answerable = course.turns.flatMap { [$0.id] + $0.questions.map(\.id) } + [course.finale.id]
        for id in dupes(answerable) { error(.course, "小問・ターン・大謎の ID「\(id)」が重なっています") }
    }

    // MARK: 1・2. 参照と値の範囲

    mutating func checkReferencesAndRanges() {
        for p in course.places {
            if p.transform.count != 16 { error(.place(p.id), "\(name(.place(p.id)))の位置の数が 16 個ではありません") }
            if let v = p.view {
                if let d = v.maxDistance { checkRange(d, Validator.distanceRange, "距離", "m", .place(p.id)) }
                if let a = v.maxAngleDeg { checkRange(a, Validator.angleRange, "角度", "°", .place(p.id)) }
                if let dir = v.direction, dir.count != 3 { error(.place(p.id), "\(name(.place(p.id)))の見る向きは数 3 個にしてください") }
            }
        }

        for t in course.turns {
            if t.answers.isEmpty { error(.turn(t.id), "\(name(.turn(t.id)))に答えがありません") }
            for q in t.questions { checkQuestion(q, loc: .question(q.id)) }
            checkActions(t.onSolved, loc: .turn(t.id))
        }
        checkQuestion(course.finale.asQuestion, loc: .finale)
        for id in course.finale.uses where !placeIDs.contains(id) && !questionIDs.contains(id) && !itemIDs.contains(id) {
            error(.finale, "大謎の伏線「\(id)」が、置き場所・小問・アイテムのどれにもありません")
        }
        checkActions(course.finale.onSolved, loc: .finale)
        if !course.finale.onSolved.contains(.clear) && !course.gimmicks.contains(where: { $0.actions.contains(.clear) }) {
            error(.finale, "脱出（clear）する結果がどこにもありません")
        }

        for g in course.gimmicks {
            let loc = ValidationIssue.Location.gimmick(g.id)
            if g.actions.isEmpty { error(loc, "\(name(loc))に「どうなる」がありません") }
            checkPart(g.trigger, loc: loc)
            for c in g.conditions { checkPart(c, loc: loc) }
            if let m = g.memory { checkPart(m, loc: loc) }
            checkActions(g.actions, loc: loc)
            let byTime = if case .roomTime = g.trigger { true } else { false }
            if course.eras != nil, course.roomStart != nil, case .setClock = g.trigger { error(loc, "\(name(loc))の「時計を合わせた」は、部屋の時間を「時代」にしていると使えません") }
            if course.roomStart == nil, byTime || g.conditions.contains(where: \.usesRoomTime) {
                error(loc, "\(name(loc))は部屋の時刻を使いますが、「時間で変わる部屋」がオフです")
            }
        }
        if let h = course.roomStart, !course.timeValues.contains(h) { error(.course, course.eras == nil ? "部屋のはじめの時刻は 0〜23 時にしてください" : "部屋のはじめの時代がありません") }
        if let e = course.eras, !Course.eraCount.contains(e.count) || e != Set(e).sorted() { error(.course, "時代は、古い順に \(Course.eraCount.lowerBound)〜\(Course.eraCount.upperBound)つにしてください") }
        for id in Dictionary(grouping: course.timeProps, by: \.id).filter({ $0.value.count > 1 }).keys.sorted() {
            error(.course, "時刻で変わる物の ID「\(id)」が重なっています")
        }
        for p in course.timeProps {
            if !placeIDs.contains(p.place) { error(.course, "「\(p.name)」の置き場所がありません") }
            if p.looks.isEmpty || p.change?.looks.isEmpty == true { error(.course, "「\(p.name)」に姿が 1 つもありません") }
            for l in p.looks + (p.change?.looks ?? []) {
                if !course.timeValues.contains(l.from) { error(.course, "「\(p.name)」の姿に、使えない時刻があります") }
                if let i = l.item, !itemIDs.contains(i) { error(.course, "「\(p.name)」が使うアイテム「\(i)」がありません") }
            }
        }
    }

    mutating func checkQuestion(_ q: Question, loc: ValidationIssue.Location) {
        if q.answers.isEmpty { error(loc, "\(name(loc))に正解がありません") }
        if let p = q.place, !placeIDs.contains(p) { error(loc, "\(name(loc))の置き場所「\(p)」がありません") }
        if let f = q.appearsWhen, f.hasPrefix(Course.propPrefix), !flagIDs.contains(f) {
            error(loc, "\(name(loc))は、時間で変わる物が変わると出る謎ですが、「時間で変わる部屋」がオフです")
        } else if let f = q.appearsWhen, !flagIDs.contains(f) { error(loc, "\(name(loc))の出る条件の旗「\(f)」がありません") }
        if let g = q.gimmick, !gimmickIDs.contains(g) { error(loc, "\(name(loc))の仕掛け「\(g)」がありません") }
    }

    mutating func checkActions(_ actions: [Action], loc: ValidationIssue.Location) {
        for a in actions { checkPart(a, loc: loc) }
    }

    /// 部品の JSON を見て、ID と値の範囲を確かめる（部品ごとのコードを書かずに済むように）
    mutating func checkPart(_ part: some Encodable, loc: ValidationIssue.Location) {
        guard let data = try? JSONEncoder().encode(part),
              let obj = try? JSONSerialization.jsonObject(with: data) else { return }
        walk(obj, loc: loc)
    }

    mutating func walk(_ obj: Any, loc: ValidationIssue.Location) {
        if let arr = obj as? [Any] {
            for x in arr { walk(x, loc: loc) }
            return
        }
        guard let dict = obj as? [String: Any] else { return }
        let kind = dict["kind"] as? String ?? ""
        for (key, value) in dict {
            switch key {
            case "target":
                if let s = value as? String, !placeIDs.contains(s), !itemIDs.contains(s) {
                    error(loc, "\(name(loc))の対象「\(s)」が、置き場所にもアイテムにもありません")
                }
            case "place":
                if let s = value as? String { ref(s, placeIDs, "置き場所", loc) }
            case "places", "targets":
                for s in value as? [String] ?? [] { ref(s, placeIDs, "置き場所", loc) }
            case "item":
                if let s = value as? String { ref(s, itemIDs, "アイテム", loc) }
            case "items":
                for s in value as? [String] ?? [] { ref(s, itemIDs, "アイテム", loc) }
            case "question":
                // きっかけ answer はターンの答えにも使える
                if let s = value as? String { ref(s, kind == "answer" ? questionIDs.union(turnIDs) : questionIDs, "小問", loc) }
            case "turn":
                if let s = value as? String { ref(s, turnIDs, "ターン", loc) }
            case "flag":
                if let s = value as? String { ref(s, flagIDs, "旗", loc) }
            case "counter":
                if let s = value as? String { ref(s, counterIDs, "数の記憶", loc) }
            case "slots":
                for (p, i) in value as? [String: String] ?? [:] {
                    ref(p, placeIDs, "置き場所", loc)
                    ref(i, itemIDs, "アイテム", loc)
                }
            case "count" where kind == "rub", "n":
                if let n = value as? Double { checkRange(n, Validator.countRange, "回数", "回", loc) }
            case "seconds":
                if let n = value as? Double { checkRange(n, Validator.secondsRange, "秒", "秒", loc) }
            case "from", "to":
                if kind == "roomTime", let n = value as? Double { if !course.timeValues.contains(Int(n)) { error(loc, course.eras == nil ? "\(name(loc))の時刻 \(fmt(n))時 は、0〜23時 にしてください" : "\(name(loc))が使う時代がありません") } }
                if let s = value as? String { ref(s, questionIDs.union(turnIDs), "小問・ターン", loc) }
            case "start" where kind == "setClock":
                if let n = value as? Double { checkRange(n, 0...23, "はじめの時刻", "時", loc) }
            case "hours":
                if let n = value as? Double { checkRange(n, 1...23, "進める時間", "時間", loc) }
            case "distance":
                if let n = value as? Double { checkRange(n, Validator.distanceRange, "距離", "m", loc) }
            default:
                if value is [Any] || value is [String: Any] { walk(value, loc: loc) }
            }
        }
    }

    mutating func ref(_ id: String, _ set: Set<String>, _ what: String, _ loc: ValidationIssue.Location) {
        if !set.contains(id) { error(loc, "\(name(loc))が使う\(what)「\(id)」がありません") }
    }

    mutating func checkRange(_ v: Double, _ r: ClosedRange<Double>, _ what: String, _ unit: String, _ loc: ValidationIssue.Location) {
        if !r.contains(v) {
            error(loc, "\(name(loc))の\(what) \(fmt(v))\(unit) は、\(fmt(r.lowerBound))〜\(fmt(r.upperBound))\(unit) にしてください")
        }
    }

    func fmt(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(v)
    }

    // MARK: 3. つなぎ方

    mutating func checkJoins() {
        for t in course.turns {
            let loc = ValidationIssue.Location.turn(t.id)
            if t.join.picks.isEmpty {
                error(loc, "\(name(loc))のつなぎ方がありません")
                continue
            }
            do {
                let joined = try Answers.joined(t)
                if let clue = t.clue {
                    if Answers.normalize(clue) != joined {
                        error(loc, "\(name(loc))のつなぎ方から出る「\(joined)」が、ヒントの言葉「\(clue)」と違います")
                    }
                } else if let official = t.answers.first, Answers.normalize(official) != joined {
                    error(loc, "\(name(loc))のつなぎ方から出る「\(joined)」が、正式な答え「\(official)」と違います")
                }
            } catch {
                switch error {
                case .unknownQuestion(let q):
                    self.error(loc, "\(name(loc))のつなぎ方が、このターンにない小問「\(q)」を使っています")
                case .noAnswer(let q):
                    self.error(loc, "\(name(.question(q)))に正解がないので、文字を取り出せません")
                case .notHiragana(let q, let a):
                    self.error(.question(q), "\(name(.question(q)))の正式な答え「\(a)」はひらがなにしてください（文字の取り出しに使うため）")
                case .indexOutOfRange(let q, let i, let len):
                    self.error(loc, "\(name(loc))のつなぎ方：\(name(.question(q)))の \(i) 文字目は取り出せません（1〜\(len) 文字目）")
                }
            }
        }
    }

    // MARK: 4. 仕掛けの小問

    mutating func checkGimmickQuestions() {
        for t in course.turns {
            for q in t.questions where q.kind == .gimmick {
                let solvedByGimmick = course.gimmicks.contains { $0.actions.contains(.solve(question: q.id)) }
                // ★仮：答えを打ち込む仕掛けの小問（見本の q_d）もあるので、gimmick が実在すればよい
                let linked = q.gimmick.map { gimmickIDs.contains($0) } ?? false
                if !solvedByGimmick && !linked {
                    error(.question(q.id), "\(name(.question(q.id)))は仕掛けの小問ですが、答えを出す仕掛けがありません")
                }
            }
        }
    }

    // MARK: 5. ループ

    mutating func checkLoops() {
        let repeating = course.gimmicks.filter { $0.repeat == .always }
        // 結果が起こすできごと → それで動く仕掛け
        func next(_ g: Gimmick) -> [String] {
            var events: [Event] = []
            for a in g.actions {
                switch a {
                case .give(let i): events.append(.itemGot(item: i))
                case .setFlag(let f, true): events.append(.flagSet(flag: f))
                case .solve(let q): events.append(.solved(id: q))
                default: break
                }
            }
            return repeating.filter { h in events.contains { Run.matches(h.trigger, $0, correct: nil, ignoringTarget: false) } }.map(\.id)
        }
        let edges = Dictionary(uniqueKeysWithValues: repeating.map { ($0.id, next($0)) })
        var state: [String: Int] = [:]  // 1 = 調べ中, 2 = 済み
        var reported = Set<String>()
        func dfs(_ id: String, _ path: [String]) -> [String]? {
            state[id] = 1
            for n in edges[id] ?? [] {
                if state[n] == 1 { return path + [id, n] }
                if state[n] == nil, let cycle = dfs(n, path + [id]) { return cycle }
            }
            state[id] = 2
            return nil
        }
        for g in repeating where state[g.id] == nil {
            if let cycle = dfs(g.id, []), let start = cycle.last, !reported.contains(start) {
                reported.insert(start)
                let names = cycle.drop { $0 != start }.map { course.gimmick($0)?.title ?? $0 }
                error(.gimmick(start), "仕掛けが輪になっています：\(names.joined(separator: " → "))")
            }
        }
    }

    // MARK: 注意

    mutating func checkWarnings() {
        // 暗号の紙と正解のずれ（正解だけ直した）
        for q in course.turns.flatMap(\.questions) + [course.finale.asQuestion] {
            if let p = q.prompt.puzzle, !p.matches(q.answers) {
                warn(questionLocation(q.id), "暗号の紙を解くと「\(p.recipe.answer)」になりますが、正解とちがいます。紙を作り直してください")
            }
        }
        for q in course.allQuestions where course.timedClues(of: q.id)?.texts.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) == true {
            warn(questionLocation(q.id), "\(name(questionLocation(q.id)))の「じわじわ手がかり」に、空のものがあります")
        }
        for p in course.timeProps where course.roomStart != nil {
            if [p.looks, p.change?.looks ?? []].contains(where: { l in l.indices.contains { course.table(l).hours(of: $0) == nil } }) { warn(.course, "「\(p.name)」に、同じ時刻から始まる姿があります") }
        }
        // 使う・取る・渡すアイテム
        var given = Set<String>(), taken: [String: String] = [:], usedItems = Set<String>()
        var usedPlaces = Set<String>(), setFlags = Set<String>(), usedFlags = Set<String>()
        let allActions = course.gimmicks.flatMap { g in g.actions.map { ($0, g.id as String?) } }
            + course.turns.flatMap { t in t.onSolved.map { ($0, nil as String?) } }
            + course.finale.onSolved.map { ($0, nil as String?) }
        for (a, gid) in allActions {
            switch a {
            case .give(let i): given.insert(i)
            case .take(let i): taken[i] = gid ?? ""
            case .setFlag(let f, _): setFlags.insert(f)
            case .drawLines(let ps, _): usedPlaces.formUnion(ps)
            default: break
            }
            if let p = a.place { usedPlaces.insert(p) }
            if case .show(_, .item(let i)) = a { usedItems.insert(i) }
        }
        var itemsInConditions: [(String, String)] = []
        for g in course.gimmicks {
            var triggerItems: [String] = []
            switch g.trigger {
            case .combine(let items, _): triggerItems = items
            case .use(let i, _): triggerItems = [i]
            case .itemGot(let i): triggerItems = [i]
            default: break
            }
            if let t = g.trigger.target { usedPlaces.insert(t) }
            if case .flagSet(let f) = g.trigger { usedFlags.insert(f) }
            if case .collect(let ts) = g.memory { usedPlaces.formUnion(ts) }
            if case .slots(let m) = g.memory { usedPlaces.formUnion(m.keys); triggerItems += m.values }
            if case .sequence(let steps, _) = g.memory { usedPlaces.formUnion(steps.compactMap(\.target)) }
            var condItems: [String] = []
            func scan(_ c: Condition) {
                switch c {
                case .has(let i), .notHas(let i): condItems.append(i)
                case .flag(let f, _): usedFlags.insert(f)
                case .lookingAt(let t), .near(let t, _): usedPlaces.insert(t)
                case .anyOf(let l): l.forEach(scan)
                case .not(let x): scan(x)
                default: break
                }
            }
            g.conditions.forEach(scan)
            usedItems.formUnion(triggerItems + condItems)
            for i in condItems { itemsInConditions.append((i, g.id)) }
            // 持ち物の変化は、同じ持ち物を取る仕掛けが 2 つで 1 組なので数えない
            for i in Set(triggerItems + condItems) where taken[i] != nil && taken[i] != g.id && !Course.isPropGimmick(g.id) {
                warn(.gimmick(g.id), "\(name(.gimmick(g.id)))が使う\(name(.item(i)))は、別の仕掛けで取られたあと使えない可能性があります")
            }
        }
        for (i, gid) in itemsInConditions where !given.contains(i) {
            warn(.gimmick(gid), "\(name(.gimmick(gid)))の条件の\(name(.item(i)))は、どこでも手に入りません")
        }
        for t in course.turns {
            for q in t.questions {
                if let p = q.place { usedPlaces.insert(p) }
                if let f = q.appearsWhen { usedFlags.insert(f) }
                if q.hints.isEmpty { warn(.question(q.id), "\(name(.question(q.id)))にヒントがありません") }
            }
        }
        usedPlaces.formUnion(course.timeProps.map(\.place))
        if let p = course.finale.place { usedPlaces.insert(p) }
        if course.finale.hints.isEmpty { warn(.finale, "大謎にヒントがありません") }
        for id in course.finale.uses {
            if placeIDs.contains(id) { usedPlaces.insert(id) }
            if itemIDs.contains(id) { usedItems.insert(id) }
        }
        for p in course.places where !usedPlaces.contains(p.id) { warn(.place(p.id), "\(name(.place(p.id)))は一度も使われていません") }
        for i in course.items where !usedItems.contains(i.id) && !given.contains(i.id) {
            warn(.item(i.id), "\(name(.item(i.id)))は一度も使われていません")
        }
        for f in course.flags where !usedFlags.contains(f) && !setFlags.contains(f) {
            warn(.course, "旗「\(f)」は一度も使われていません")
        }
        // 大謎の伏線が大謎より後にしか手に入らない
        let afterFinale = Set(course.finale.onSolved.compactMap { if case .give(let i) = $0 { i } else { nil } })
        for id in course.finale.uses where afterFinale.contains(id) && !course.gimmicks.contains(where: { $0.actions.contains(.give(item: id)) }) {
            warn(.finale, "大謎の伏線\(name(.item(id)))は、大謎のあとにしか手に入りません")
        }
    }

    // MARK: 6. 詰み

    mutating func checkSolvable() {
        let result = Reachability(course: course).search()
        switch result {
        case .cleared:
            break
        case .gaveUp:
            warn(.course, "確かめきれませんでした（状態が \(Validator.maxStates) を超えました）")
        case .stuck(let state):
            var parts: [String] = []
            if let t = state.currentTurn { parts.append("ターン「\(course.turn(t)?.title ?? t)」") } else { parts.append("大謎の前") }
            let engine = Engine(course: course)
            let open = engine.availableQuestions(in: state).filter { !state.isSolved($0.id) }.map(\.title)
            if !open.isEmpty { parts.append("解けない謎：\(open.joined(separator: "・"))") }
            // まだ動いていない仕掛けが必要とするアイテム・旗
            var missing: [String] = []
            for g in course.gimmicks where !state.fired.contains(g.id) {
                for c in g.conditions {
                    if case .has(let i) = c, !state.has(i) { missing.append(course.item(i)?.name ?? i) }
                    if case .flag(let f, true) = c, !state.flag(f) { missing.append("旗 \(f)") }
                }
                if case .use(let i, _) = g.trigger, !state.has(i) { missing.append(course.item(i)?.name ?? i) }
                if case .combine(let items, _) = g.trigger {
                    missing += items.filter { !state.has($0) }.map { course.item($0)?.name ?? $0 }
                }
            }
            var seen = Set<String>()
            missing = missing.filter { seen.insert($0).inserted }
            if !missing.isEmpty { parts.append("足りない物：\(missing.joined(separator: "・"))") }
            error(.course, "クリアに届きません（詰み）。進めなくなった所：\(parts.joined(separator: "、"))")
        }
    }
}

// MARK: - 通れるかの確かめ

/// 「遊ぶ人はどのきっかけでも起こせる」とみなして、状態を広げる。
/// 新しい状態から先に調べる（通れる 1 本が見つかれば終わりなので、遊べるコースはすぐ終わる）。
struct Reachability {
    let course: Course
    let engine: Engine

    init(course: Course) {
        self.course = course
        engine = Engine(course: course)
    }

    enum Result {
        case cleared
        case stuck(GameState)
        case gaveUp
    }

    /// 状態を比べるときの鍵（見た目や記憶の途中は除く）
    func key(_ s: GameState) -> String {
        let flags = s.flags.filter(\.value).keys.sorted().joined(separator: ",")
        let counters = s.counters.keys.sorted().map { "\($0)=\(min(s.counters[$0] ?? 0, 99))" }.joined(separator: ",")
        return [s.currentTurn ?? "-", s.solved.sorted().joined(separator: ","), s.inventory.sorted().joined(separator: ","),
                flags, counters, s.fired.sorted().joined(separator: ","), s.opened.sorted().joined(separator: ","),
                s.cleared ? "C" : ""].joined(separator: "|")
    }

    func search() -> Result {
        var start = GameState.initial(for: course)
        start = engine.process(.start, state: start).state
        var stack = [start]
        var seen: Set<String> = [key(start)]
        var best = start
        while let s = stack.popLast() {
            if s.cleared { return .cleared }
            if s.solved.count > best.solved.count || s.fired.count > best.fired.count && s.solved.count == best.solved.count { best = s }
            for macro in moves(in: s, skipDecoration: true) {
                var t = s
                for (e, sensors) in macro {
                    t = engine.process(e, state: t, sensors: sensors).state
                }
                // 記憶の途中は捨てる（手順はまとめて送っている）
                t.memoryState = [:]
                let k = key(t)
                if seen.insert(k).inserted {
                    if seen.count > Validator.maxStates { return .gaveUp }
                    stack.append(t)
                }
            }
        }
        return .stuck(best)
    }

    /// 起こせる手：出ている謎の正解入力と、仕掛けごとのきっかけ（記憶があれば満たすまでの手順）
    /// skipDecoration：手がかりを足すだけの仕掛けは、進み方に関わらないので飛ばす（状態の数が増えすぎないように）
    func moves(in s: GameState, skipDecoration: Bool = false) -> [[(Event, Sensors)]] {
        var list: [[(Event, Sensors)]] = []
        for q in engine.availableQuestions(in: s) where !s.isSolved(q.id) {
            if let a = q.answers.first { list.append([(.answer(id: q.id, text: a), Sensors())]) }
        }
        if let t = s.currentTurn, let turn = course.turn(t), let a = turn.answers.first {
            list.append([(.answer(id: t, text: a), Sensors())])
        }
        for g in course.gimmicks where !(g.repeat == .once && s.fired.contains(g.id)) {
            if skipDecoration, g.actions.allSatisfy({ $0.isDecoration }) { continue }
            let sensors = Self.sensors(satisfying: g.conditions)
            let clock = timeSetting(for: g)
            if case .timer(let seconds, let from) = g.trigger {
                list.append(clock + timerMoves(g, seconds: seconds, from: from, in: s))
                continue
            }
            let steps: [Event]
            switch g.memory {
            case .count(let n)?:
                steps = Array(repeating: Self.event(for: g.trigger), count: max(n, 1)).enumerated().map { i, e in
                    if case .rub(let t, let c) = e { return .rub(target: t, count: c * (i + 1)) }
                    return e
                }
            case .sequence(let st, _)?:
                steps = st.map { Self.event(for: $0) }
            case .collect(let targets)?:
                steps = targets.compactMap { Self.event(for: g.trigger, target: $0) }
            case .slots(let map)?:
                steps = map.map { .use(item: $0.value, target: $0.key) }
            case .pattern(let p)?:
                steps = p.compactMap { Self.event(for: g.trigger, target: $0) }
            case .hold(let sec)?:
                var s1 = sensors, s2 = sensors
                s1.elapsed = 0
                s2.elapsed = sec
                list.append(clock + [(Self.event(for: g.trigger), s1), (Self.event(for: g.trigger), s2)])
                continue
            default:
                steps = [event(for: g)]
            }
            list.append(clock + steps.map { ($0, sensors) })
        }
        return list
    }

    /// 部屋の時刻の条件があるなら、先に、満たす時刻へ合わせる手（合う時刻がなければ空）
    private func timeSetting(for g: Gimmick) -> [(Event, Sensors)] {
        guard course.roomStart != nil, g.conditions.contains(where: \.usesRoomTime), let hour = hour(for: g) else { return [] }
        return [(.roomTimeSet(hour: hour), Sensors(elapsed: 0))]
    }

    /// 仕掛けのきっかけと条件が、どちらも合う部屋の時刻
    private func hour(for g: Gimmick) -> Int? {
        course.timeValues.first { h in
            if case .roomTime(let r) = g.trigger, !r.contains(h) { return false }
            if case .setClock(_, let s, let n, _) = g.trigger, RoomHours.wrap(s + n) != h { return false }
            return g.conditions.allSatisfy { $0.holds(atRoomHour: h) != false }
        }
    }

    /// きっかけに合うできごと。部屋の時刻を使うコースでは、時計のきっかけも部屋の時刻を合わせて起こす
    private func event(for g: Gimmick) -> Event {
        switch g.trigger {
        case .setClock where course.roomStart != nil, .roomTime: .roomTimeSet(hour: hour(for: g) ?? 0)
        default: Self.event(for: g.trigger)
        }
    }

    /// 時間がたつまで待つ手。謎から測るなら、先にカードを開く。記憶の回数だけくり返す
    private func timerMoves(_ g: Gimmick, seconds: Double, from: String?, in s: GameState) -> [(Event, Sensors)] {
        var now = s.times?.values.max() ?? 0
        var steps: [(Event, Sensors)] = from.map { [(.opened(question: $0), Sensors(elapsed: now))] } ?? []
        let times = if case .count(let n)? = g.memory { max(n, 1) } else { 1 }
        for _ in 0..<times {
            now = max(now + seconds, Self.sensors(satisfying: g.conditions).elapsed ?? 0)
            var sensors = Self.sensors(satisfying: g.conditions)
            sensors.elapsed = now
            steps.append((.tick, sensors))
        }
        return steps
    }

    /// きっかけに合うできごと
    static func event(for t: Trigger, target: String? = nil) -> Event {
        switch t {
        case .start: .start
        case .tap(let x): .tap(target: target ?? x)
        case .lookAt(let x, let s): .lookAt(target: target ?? x, seconds: s)
        case .approach(let x, let d): .approach(target: target ?? x, distance: d)
        case .peek(let x): .peek(target: target ?? x)
        case .rub(let x, let n): .rub(target: target ?? x, count: max(n, 1))
        case .pinch(let x): .pinch(target: target ?? x)
        case .trace(let x, let shape): .trace(target: target ?? x, shape: shape)
        case .shake: .shake
        case .tilt(let d): .tilt(direction: d)
        case .combine(let items, _): .combine(items: items)
        case .use(let i, let x): .use(item: i, target: target ?? x)
        case .answer(let q, _):
            // 正解のときは謎の正解入力の手で起きるので、ここではまちがいを送る
            .answer(id: q, text: "\u{1}")
        case .solved(let st): .solved(id: st.id)
        case .itemGot(let i): .itemGot(item: i)
        case .flagSet(let f): .flagSet(flag: f)
        case .timer: .tick
        case .setClock(let x, _, let h, _): .clockSet(target: target ?? x, hours: h)
        case .roomTime(let r): .roomTimeSet(hour: r.from)
        }
    }

    /// 条件のうち、AR の値で決まるものを満たすセンサー
    static func sensors(satisfying conditions: [Condition]) -> Sensors {
        var s = Sensors(elapsed: 0)
        func apply(_ c: Condition) {
            switch c {
            case .lookingAt(let t): s.lookingAt = t
            case .near(let t, let d): s.distances[t] = d
            case .phoneHeight(let lo, let hi): s.phoneHeight = lo ?? hi ?? 1
            case .elapsed(let op, let sec):
                switch op {
                case .gt: s.elapsed = sec + 1
                case .lt: s.elapsed = max(sec - 1, 0)
                case .ne: s.elapsed = sec + 1
                default: s.elapsed = sec
                }
            case .anyOf(let l): if let f = l.first { apply(f) }
            default: break
            }
        }
        conditions.forEach(apply)
        return s
    }
}
