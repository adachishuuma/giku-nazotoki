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
    /// カメラ（validator.md 7〜9）
    public static let textSecondsRange = 0.5...60.0
    public static let alignDistanceRange = 0.1...1.0
    public static let alignAngleRange = 3.0...30.0
    public static let alignPiecesRange = 2...20
    public static let alignDepthRange = 0.2...5.0
    public static let alignSpanRange = 5.0...90.0
    /// そろう絵の破片が、ほかの置き場所とこれより近いと注意（m、★仮）
    public static let alignNearWarning = 0.15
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
            if let a = p.align { checkAlign(a, place: p) }
        }
        checkCamera()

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
        }
    }

    // MARK: カメラ（validator.md 7〜9）

    mutating func checkAlign(_ a: AlignArt, place p: Place) {
        let loc = ValidationIssue.Location.place(p.id)
        checkRange(a.distance, Validator.alignDistanceRange, "そろったとみなす距離", "m", loc)
        checkRange(a.angleDeg, Validator.alignAngleRange, "そろったとみなす角度", "°", loc)
        checkRange(Double(a.pieces), Double(Validator.alignPiecesRange.lowerBound)...Double(Validator.alignPiecesRange.upperBound), "破片の数", "個", loc)
        checkRange(a.depthMin, Validator.alignDepthRange, "破片の近い方の奥行き", "m", loc)
        checkRange(a.depthMax, Validator.alignDepthRange, "破片の遠い方の奥行き", "m", loc)
        if a.depthMin >= a.depthMax { error(loc, "\(name(loc))のそろう絵の奥行きは、近い方を遠い方より小さくしてください") }
        checkRange(a.spanDeg, Validator.alignSpanRange, "絵の広さ", "°", loc)
        let hasText = !(a.text ?? "").isEmpty, hasImage = !(a.image ?? "").isEmpty
        if hasText == hasImage { error(loc, "\(name(loc))のそろう絵は、文字と絵のどちらか 1 つだけにしてください") }
        if let asp = a.aspect, asp <= 0 { error(loc, "\(name(loc))のそろう絵の横縦の比は 0 より大きくしてください") }
    }

    /// 写真を使う部品があるのにカメラが手に入らない・写せない置き場所（7・8）
    mutating func checkCamera() {
        var photoTargets: [(targets: [String], gimmick: String)] = []
        var usesCamera: [String] = []
        for g in course.gimmicks {
            switch g.trigger {
            case .photo(let t):
                usesCamera.append(g.id)
                photoTargets.append((t, g.id))
            case .aligned:
                usesCamera.append(g.id)
            case .combine(_, _, let conds) where !conds.isEmpty:
                usesCamera.append(g.id)
                photoTargets += conds.map { ($0, g.id) }
            default: break
            }
            func scan(_ c: Condition) {
                switch c {
                case .hasPhoto(let t):
                    usesCamera.append(g.id)
                    photoTargets.append((t, g.id))
                case .fromViewpoint: usesCamera.append(g.id)
                case .anyOf(let l): l.forEach(scan)
                case .not(let x): scan(x)
                default: break
                }
            }
            g.conditions.forEach(scan)
            if g.actions.contains(where: { if case .tagPhoto = $0 { true } else { false } }) { usesCamera.append(g.id) }
        }
        let allActions = course.gimmicks.flatMap(\.actions) + course.turns.flatMap(\.onSolved) + course.finale.onSolved
        if let first = usesCamera.first, !allActions.contains(.give(item: cameraItemID)) {
            error(.gimmick(first), "\(name(.gimmick(first)))は写真を使いますが、カメラ（アイテム \(cameraItemID)）を渡す仕掛けがありません")
        }
        var reported = Set<String>()
        for (targets, gid) in photoTargets {
            for t in targets where placeIDs.contains(t) && !reported.contains(t) {
                if Reachability.shot(showing: [t], course: course, state: nil) == nil {
                    reported.insert(t)
                    error(.gimmick(gid), "\(name(.gimmick(gid)))の\(name(.place(t)))は、どこから撮っても写せません（見え方の条件を見直してください）")
                }
            }
        }
    }

    mutating func checkQuestion(_ q: Question, loc: ValidationIssue.Location) {
        if q.answers.isEmpty { error(loc, "\(name(loc))に正解がありません") }
        if let p = q.place, !placeIDs.contains(p) { error(loc, "\(name(loc))の置き場所「\(p)」がありません") }
        if let f = q.appearsWhen, !flagIDs.contains(f) { error(loc, "\(name(loc))の出る条件の旗「\(f)」がありません") }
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
            case "targets" where kind == "photo" || kind == "hasPhoto":
                for s in value as? [String] ?? [] { ref(s, placeIDs.union(itemIDs), "置き場所・アイテム", loc) }
            case "photos" where kind == "combine":
                for s in (value as? [[String]] ?? []).flatMap({ $0 }) { ref(s, placeIDs.union(itemIDs), "置き場所・アイテム", loc) }
            case "art":
                if let s = value as? String {
                    if !placeIDs.contains(s) {
                        ref(s, placeIDs, "置き場所", loc)
                    } else if course.place(s)?.align == nil {
                        error(loc, "\(name(loc))が使う置き場所「\(course.place(s)?.label ?? s)」に、そろう絵がありません")
                    }
                }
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
            case "seconds" where kind == "showText":
                if let n = value as? Double { checkRange(n, Validator.textSecondsRange, "消えるまでの秒", "秒", loc) }
            case "seconds":
                if let n = value as? Double { checkRange(n, Validator.secondsRange, "秒", "秒", loc) }
            case "distance" where kind == "fromViewpoint":
                if let n = value as? Double { checkRange(n, Validator.alignDistanceRange, "視点からの距離", "m", loc) }
            case "angle" where kind == "fromViewpoint":
                if let n = value as? Double { checkRange(n, Validator.alignAngleRange, "視点からの角度", "°", loc) }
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
            case .combine(let items, _, _): triggerItems = items
            case .use(let i, _): triggerItems = [i]
            case .itemGot(let i): triggerItems = [i]
            default: break
            }
            if let t = g.trigger.target { usedPlaces.insert(t) }
            switch g.trigger {
            case .photo(let t): usedPlaces.formUnion(t); usedItems.formUnion(t)
            case .aligned(let a): usedPlaces.insert(a)
            case .combine(_, _, let c): usedPlaces.formUnion(c.joined()); usedItems.formUnion(c.joined())
            default: break
            }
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
                case .hasPhoto(let t): usedPlaces.formUnion(t); usedItems.formUnion(t)
                case .fromViewpoint(let a, _, _): usedPlaces.insert(a)
                case .anyOf(let l): l.forEach(scan)
                case .not(let x): scan(x)
                default: break
                }
            }
            g.conditions.forEach(scan)
            usedItems.formUnion(triggerItems + condItems)
            for i in condItems { itemsInConditions.append((i, g.id)) }
            for i in Set(triggerItems + condItems) where taken[i] != nil && taken[i] != g.id {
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
        // そろう絵の破片が、ほかの置き場所と近すぎる
        for p in course.places where p.align != nil {
            let others = course.places.filter { $0.id != p.id && $0.transform.count == 16 }.map { ($0, Vec3.position(of: $0.transform)) }
            let near = Set(PhotoMath.pieces(for: p).flatMap { piece in
                others.filter { (Vec3(piece.world)! - $0.1).length < Validator.alignNearWarning }.map(\.0.label)
            })
            if !near.isEmpty {
                warn(.place(p.id), "\(name(.place(p.id)))の破片が、\(near.sorted().joined(separator: "・"))と近すぎます（タップしにくい）")
            }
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
                if case .combine(let items, _, _) = g.trigger {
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
                s.cleared ? "C" : "",
                Set(s.allPhotos.map { ($0.places + $0.items).sorted().joined(separator: "+") + "#" + $0.tags.sorted().joined(separator: "+") })
                    .sorted().joined(separator: ",")].joined(separator: "|")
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
            for macro in moves(in: s) {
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
    func moves(in s: GameState) -> [[(Event, Sensors)]] {
        var list: [[(Event, Sensors)]] = []
        for q in engine.availableQuestions(in: s) where !s.isSolved(q.id) {
            if let a = q.answers.first { list.append([(.answer(id: q.id, text: a), Sensors())]) }
        }
        if let t = s.currentTurn, let turn = course.turn(t), let a = turn.answers.first {
            list.append([(.answer(id: t, text: a), Sensors())])
        }
        for g in course.gimmicks where !(g.repeat == .once && s.fired.contains(g.id)) {
            let sensors = Self.sensors(satisfying: g.conditions)
            if let macro = cameraMacro(for: g, in: s) {
                if !macro.isEmpty { list.append(macro.map { ($0, sensors) }) }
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
                list.append([(Self.event(for: g.trigger), s1), (Self.event(for: g.trigger), s2)])
                continue
            default:
                steps = [Self.event(for: g.trigger)]
            }
            list.append(steps.map { ($0, sensors) })
        }
        return list
    }

    // MARK: カメラ

    /// 写真が要る仕掛けの手（撮ったことにする写真と、そのあとのできごと）。写真が要らない仕掛けなら nil、撮れなければ空
    func cameraMacro(for g: Gimmick, in s: GameState) -> [Event]? {
        var needs: [[String]] = []
        for c in g.conditions {
            if case .hasPhoto(let t) = c, !s.allPhotos.contains(where: { $0.shows(t) }) { needs.append(t) }
        }
        let viewArt = g.conditions.lazy.compactMap { c -> String? in
            if case .fromViewpoint(let a, _, _) = c { a } else { nil }
        }.first
        var tail: [Event] = []
        switch g.trigger {
        case .photo(let targets):
            if let art = viewArt {
                guard let p = course.place(art) else { return [] }
                tail = [.photo(PhotoShot(transform: p.transform))]
            } else if targets.isEmpty {
                tail = [.photo(PhotoShot(position: [0, -50, 0], orientation: [0, 0, 0, 1]))]
            } else {
                guard let shot = Self.shot(showing: targets, course: course, state: s) else { return [] }
                tail = [.photo(shot)]
            }
        case .aligned(let art):
            guard let p = course.place(art) else { return [] }
            tail = [.photo(PhotoShot(transform: p.transform))]
        case .combine(let items, _, let conds) where !conds.isEmpty:
            needs += conds
            let first = (s.photoSerial ?? 0) + needs.count - conds.count + 1
            tail = [.combine(items: items, photos: conds.indices.map { "photo_\(first + $0)" })]
        default:
            if needs.isEmpty { return nil }
            tail = [Self.event(for: g.trigger)]
        }
        guard g.memory == nil || needs.isEmpty else { return nil }
        var macro: [Event] = []
        for t in needs {
            guard let shot = Self.shot(showing: t, course: course, state: s) else { return [] }
            macro.append(.photo(shot))
        }
        return macro + tail
    }

    /// 書いた置き場所・アイテムが全部写る写真（正面から。見え方の条件を満たす位置を探す）
    static func shot(showing targets: [String], course: Course, state: GameState?) -> PhotoShot? {
        var places: [Place] = []
        for t in targets {
            if let p = course.place(t) {
                places.append(p)
            } else if let state, let p = state.visible.lazy.compactMap({ e -> Place? in
                if case .show(let pid, .item(t)) = e.action { course.place(pid) } else { nil }
            }).first {
                places.append(p)
            } else {
                return nil
            }
        }
        guard !places.isEmpty, places.allSatisfy({ $0.transform.count == 16 }) else { return nil }
        let points = places.map { Vec3.position(of: $0.transform) }
        let center = points.reduce(Vec3(0, 0, 0), +) * (1 / Double(points.count))
        var dirs: [Vec3] = places.compactMap { $0.view?.direction.flatMap(Vec3.init) }
        dirs += (0..<8).map { i in Vec3(sin(Double(i) * .pi / 4), 0, -cos(Double(i) * .pi / 4)) }
        dirs += [Vec3(0, -1, 0.01), Vec3(0, 1, 0.01)]
        var heights: [Double?] = [nil]
        for p in places {
            if let v = p.view, v.minHeight != nil || v.maxHeight != nil {
                let lo = v.minHeight ?? 0, hi = v.maxHeight ?? lo + 2
                heights = [(lo + hi) / 2]
            }
        }
        for dir in dirs {
            let f = dir.normalized
            for dist in [0.3, 0.6, 1.0, 1.5, 2.0, 2.5] {
                for h in heights {
                    let shot = PhotoShot(position: (center - f * dist).array, orientation: Quat.looking(f).array, phoneHeight: h)
                    if places.allSatisfy({ PhotoMath.isVisible($0, in: shot) }) { return shot }
                }
            }
        }
        return nil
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
        case .combine(let items, _, _): .combine(items: items)
        case .photo: .photo(PhotoShot(position: [0, 0, 0], orientation: [0, 0, 0, 1]))
        case .aligned(let a): .aligned(art: a)
        case .use(let i, let x): .use(item: i, target: target ?? x)
        case .answer(let q, _):
            // 正解のときは謎の正解入力の手で起きるので、ここではまちがいを送る
            .answer(id: q, text: "\u{1}")
        case .solved(let st): .solved(id: st.id)
        case .itemGot(let i): .itemGot(item: i)
        case .flagSet(let f): .flagSet(flag: f)
        case .timer: .start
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
