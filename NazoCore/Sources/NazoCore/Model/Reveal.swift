import Foundation

/// 謎の出し方のひな形。「この場所で○○すると謎が出る」を選ぶだけで、旗・仕掛け・アイテムをまとめて作る。
/// 作るのはふつうの仕掛け（データ）なので、エンジンに特別な処理はない。
public enum RevealStyle: String, CaseIterable, Sendable {
    /// 見つめる
    case look
    /// 指でこする
    case rub
    /// 近づく
    case approach
    /// 宝箱をタップ
    case chest
    /// カギで宝箱を開ける（カギは前の謎を解くともらえる）
    case keyChest
    // 道具を使うと出る（ToolKind と同じ名前）
    case blacklight, mirror, megaphone
    /// 時間で変わる物（氷・影・日付）に、道具の時計を使って針を進める
    case clock

    /// 「この時刻の間だけ」を付けられるか（時計は、それ自体が時間の決まりなので付けない）
    public var canLimitHours: Bool { self != .clock }

    /// 道具を使うと出るなら、その道具
    public var tool: ToolKind? { ToolKind(rawValue: rawValue) }

    /// 地図に出す、はじめのことば。何をすればよいかは言わず、ためしたくなるように書く
    public var defaultGuide: String {
        switch self {
        case .look: "だれかの 視線を ずっと 待っている場所が ある…"
        case .rub: "ほこりを かぶった お宝が ある。このままでは 使えない…"
        case .approach: "小さな 小さな 声が する。ここからでは 聞きとれない…"
        case .chest: "古い宝箱が ねむっている。カギは かかっていないようだ…"
        case .keyChest: "かたく 閉ざされた 宝箱。ぴったり合う カギは どこに…"
        case .clock: ClockSetting().guide
        default: tool?.guide ?? ""
        }
    }

    /// ヒントを開いたときだけ見せる、やり方
    public var defaultHint: String {
        switch self {
        case .look: "2秒くらい、じーっと 見つめてみよう"
        case .rub: "指で ゴシゴシ こすって、みがいてみよう"
        case .approach: "もっと 近づいてみよう"
        case .chest: "宝箱を タップしてみよう"
        case .keyChest: "カギは 謎を解いたり、部屋を さがしたりすると 見つかるよ（かけらは 持ち物の 合成台で 合わせる）。カギは「部屋で使う」で 宝箱へ"
        case .clock: ClockSetting().hint
        default: tool?.hint ?? ""
        }
    }

    /// 前の版の、やり方まで言ってしまうことば。残っていたら新しいことばに替える
    static let oldGuides: Set<String> = ["ここを じーっと 見つめてみよう", "ここを 指で こすってみよう", "もっと 近づいてみよう",
                                         "宝箱だ！ タップしてみよう", "カギが かかっている。カギを あつめて 使おう",
                                         // なくした出し方「くり返す1日」のことば（宝箱として読む）
                                         "鳥が 鳴きはじめる ころだけ、目を さます ものが いる…", "影が いちばん 短い ころだけ、目を さます ものが いる…",
                                         "空が オレンジ色に そまる ころだけ、目を さます ものが いる…", "月が のぼる ころだけ、目を さます ものが いる…"]

    /// 謎が出るまで場所に置いておく形（アプリが用意した形の名前）
    var model: String? {
        switch self {
        case .chest, .keyChest: "chest"
        case .rub: "dusty"
        default: nil
        }
    }

    /// 動いたときの効果
    var effect: EffectKind {
        switch self {
        case .chest, .keyChest: .open
        case .blacklight: .blacklight
        default: .sparkle
        }
    }

    var message: String {
        switch self {
        case .chest, .keyChest: "宝箱が開いて、謎があらわれた！"
        case .rub: "ピカピカになった！ 謎があらわれた！"
        case .clock: "時が 動いた！ 謎があらわれた！"
        case .look, .approach: "謎があらわれた！"
        default: tool?.message ?? "謎があらわれた！"
        }
    }
}

/// 1 つの謎の出し方
public struct Reveal: Equatable, Sendable {
    public var style: RevealStyle
    public var guide: String
    public var hint: String
    /// カギをくれる謎（keyChest だけ）。カギの出どころが 1 つならカギ、2 つ以上なら「かけら」を集めて合わせる
    public var keyFrom: [String]
    /// カギを隠しておく置き場所（keyChest だけ）。遊ぶ人が部屋で見つけてタップすると拾える。nil なら部屋には置かない
    public var keyPlace: String?
    /// 唱える言葉（megaphone だけ）。どれか 1 つを言えばよい
    public var words: [String]
    /// 謎の場所を映しながら唱えるか（megaphone だけ）。false なら、部屋のどこで言ってもよい
    public var facing: Bool

    /// 拡声器の、はじめの言葉
    public static let defaultWords = ["ひらけごま"]

    /// 時計の決まり（clock だけ）
    public var clock: ClockSetting
    /// 謎が出る、部屋の時刻。nil ならいつでも（部屋の時刻を使うコースだけ。時計の出し方には付けない）
    public var hours: RoomHours?

    public init(_ style: RevealStyle, guide: String? = nil, hint: String? = nil, keyFrom: [String] = [], keyPlace: String? = nil,
                clock: ClockSetting = ClockSetting(), hours: RoomHours? = nil,
                words: [String]? = nil, facing: Bool = false) {
        self.style = style
        self.clock = clock
        self.hours = style.canLimitHours ? hours : nil
        self.guide = guide ?? Self.defaultGuide(style, clock)
        self.hint = hint ?? Self.defaultHint(style, clock)
        self.keyFrom = keyFrom
        self.keyPlace = keyPlace
        self.words = words ?? (style == .megaphone ? Self.defaultWords : [])
        self.facing = facing
    }

    /// カギの出どころの数（謎＋部屋）
    public var keySourceCount: Int { keyFrom.count + (keyPlace == nil ? 0 : 1) }

    /// 謎が出るまで場所に置いておく形。時計を使う物は、選んだ物（氷・日時計・日めくり）の形
    var model: String? { style == .clock ? clock.scene.model : style.model }

    /// 時計に合わせた、はじめのことばとヒント
    public var defaultGuide: String { Self.defaultGuide(style, clock) }
    public var defaultHint: String { Self.defaultHint(style, clock) }

    private static func defaultGuide(_ s: RevealStyle, _ c: ClockSetting) -> String {
        s == .clock ? c.guide : s.defaultGuide
    }

    private static func defaultHint(_ s: RevealStyle, _ c: ClockSetting) -> String {
        s == .clock ? c.hint : s.defaultHint
    }

    /// 同じ出し方で、一部だけ変えたもの。時計を変えたら、書き直していないことばも新しくする
    public func with(guide: String? = nil, hint: String? = nil, keyFrom: [String]? = nil, keyPlace: String?? = nil,
                     clock: ClockSetting? = nil, hours: RoomHours?? = nil,
                     words: [String]? = nil, facing: Bool? = nil) -> Reveal {
        Reveal(style, guide: guide ?? (self.guide == defaultGuide ? nil : self.guide), hint: hint ?? (self.hint == defaultHint ? nil : self.hint),
               keyFrom: keyFrom ?? self.keyFrom, keyPlace: keyPlace ?? self.keyPlace, clock: clock ?? self.clock, hours: hours ?? self.hours,
               words: words ?? self.words, facing: facing ?? self.facing)
    }

    /// 合成台に置ける数
    public static let maxKeySources = 4

    /// ひな形が作った仕掛け・旗・アイテムの ID の頭。手で作る ID（g_1 など）とは「:」で見分ける
    static let gimmickPrefixes = ["show:", "box:", "key:", "join:"]
    static let itemPrefixes = ["key:", "piece:"]
    static let flagPrefix = "show:"

    public static func isTemplateGimmick(_ id: String) -> Bool { gimmickPrefixes.contains { id.hasPrefix($0) } }
    public static func isTemplateItem(_ id: String) -> Bool { itemPrefixes.contains { id.hasPrefix($0) } }
    public static func isTemplateFlag(_ id: String) -> Bool { id.hasPrefix(flagPrefix) }
}

extension Course {
    /// 小問と大謎を、遊ぶ順に並べたもの
    public var allQuestions: [Question] { turns.flatMap(\.questions) + [finale.asQuestion] }

    /// ひな形で決めた出し方。最初から出る謎・手で作った仕掛けで出る謎なら nil
    public func reveal(of questionID: String) -> Reveal? {
        guard question(questionID)?.appearsWhen == "show:\(questionID)", let g = gimmick("show:\(questionID)") else { return nil }
        let style: RevealStyle
        var words: [String]?
        var clock = ClockSetting()
        switch g.trigger {
        case .lookAt: style = .look
        case .rub: style = .rub
        case .approach: style = .approach
        case .tap:
            // 前の版の「まっくらな部屋」（スイッチをタップ）も、タップで出る宝箱として読む（真っ暗な部屋はなくした：2026-12-29）
            style = .chest
        case .setClock(_, let start, let hours, let scene):
            clock = ClockSetting(start: start, hours: hours, scene: scene)
            style = .clock
        case .use(let item, _, _):
            if item.hasPrefix("tool:") {
                // なくした道具（前の版の虫眼鏡など）は、ひな形として読まない
                guard let tool = ToolKind(itemID: item), let s = RevealStyle(rawValue: tool.rawValue) else { return nil }
                style = s
            } else {
                style = .keyChest
            }
        case .speak(let w):
            style = .megaphone
            words = w
        default: return nil
        }
        let sources = gimmicks.filter { $0.id.hasPrefix("key:\(questionID):") }.compactMap { g -> String? in
            if case .solved(.question(let q)) = g.trigger { q } else { nil }
        }
        let keyPlace = gimmick("key:\(questionID):room").flatMap { g -> String? in
            if case .tap(let p) = g.trigger { p } else { nil }
        }
        let guide = g.guide.map { RevealStyle.oldGuides.contains($0) ? style.defaultGuide : $0 } ?? ""
        let hours = g.conditions.compactMap { if case .roomTime(let r) = $0 { r } else { nil } }.first
        return Reveal(style, guide: guide, hint: g.hint?.hasPrefix("画面の上で 時間が ぐるぐる") == true ? nil : g.hint, keyFrom: sources, keyPlace: keyPlace, clock: clock, hours: hours,
                      words: words, facing: style == .megaphone && g.conditions.contains { if case .lookingAt = $0 { true } else { false } })
    }

    /// ひな形が作った仕掛け・旗が、どの謎のものか
    public func question(ofTemplate id: String) -> Question? {
        guard Reveal.isTemplateGimmick(id), let colon = id.firstIndex(of: ":") else { return nil }
        let rest = id[id.index(after: colon)...]
        return allQuestions.first { rest == $0.id || rest.hasPrefix($0.id + ":") }
    }

    /// カギをくれる謎に選べるもの：この謎より前に解く謎（あとの謎を選ぶと詰むため）
    public func keySources(for questionID: String) -> [Question] {
        Array(allQuestions.prefix { $0.id != questionID })
    }

    /// 出し方を決める。nil なら最初から出す。置き場所のない謎には付けられない（false を返す）
    @discardableResult
    public mutating func setReveal(_ reveal: Reveal?, for questionID: String) -> Bool {
        guard let q = question(questionID) else { return false }
        if reveal != nil, q.place.flatMap({ place($0) }) == nil { return false }
        var all = currentReveals()
        all[questionID] = reveal
        if reveal == nil, q.appearsWhen == "show:\(questionID)" || q.appearsWhen?.hasPrefix(Self.propPrefix) == true { setAppearsWhen(nil, for: questionID) }
        rebuild(all)
        return true
    }

    /// 謎やターンを足した・消した・動かした・場所を変えたあとに、ひな形の仕掛けを今の形に合わせて作り直す（何度呼んでも同じ）
    public mutating func refreshReveals() {
        rebuild(currentReveals())
        refreshTrail()
        refreshTimedClues()
        refreshMemos()
    }

    public mutating func removeQuestion(_ id: String) {
        for i in turns.indices {
            turns[i].questions.removeAll { $0.id == id }
            turns[i].join.picks.removeAll { $0.question == id }
        }
        finale.uses.removeAll { $0 == id }
        refreshReveals()
    }

    public mutating func removeTurn(_ id: String) {
        let gone = Set(turn(id)?.questions.map(\.id) ?? [])
        turns.removeAll { $0.id == id }
        finale.uses.removeAll { gone.contains($0) }
        refreshReveals()
    }

    /// 「合わせる台」を「合成台」に改名した（2026-12-31）。アプリが用意したヒントだけ直し、作る人が書いたことばは変えない
    static let renamedHints = [
        "写真を 左 → 右の順に 合わせる台に置こう": "写真を 左 → 右の順に 合成台に置こう",
        "持ち物の台で かけらを 合わせて、できたカギを 宝箱に 使おう": "持ち物の 合成台で かけらを 合わせて、できたカギを 宝箱に 使おう",
        "カギは 謎を解いたり、部屋を さがしたりすると 見つかるよ（かけらは 持ち物の台で 合わせる）。カギは「部屋で使う」で 宝箱へ": RevealStyle.keyChest.defaultHint,
    ]

    /// 前の版で保存したコースの、アプリが用意したヒントを新しい名前にそろえる
    public mutating func refreshRenamedHints() {
        func new(_ s: String) -> String { Self.renamedHints[s] ?? s }
        for t in turns.indices {
            for i in turns[t].questions.indices { turns[t].questions[i].hints = turns[t].questions[i].hints.map(new) }
        }
        finale.hints = finale.hints.map(new)
        for i in gimmicks.indices { gimmicks[i].hint = gimmicks[i].hint.map(new) }
    }

    // MARK: 中身

    private func currentReveals() -> [String: Reveal] {
        var all: [String: Reveal] = [:]
        for q in allQuestions { all[q.id] = reveal(of: q.id) }
        return all
    }

    mutating func setAppearsWhen(_ flag: String?, for id: String) {
        if finale.id == id { finale.appearsWhen = flag }
        for t in turns.indices {
            for i in turns[t].questions.indices where turns[t].questions[i].id == id { turns[t].questions[i].appearsWhen = flag }
        }
    }

    private mutating func rebuild(_ all: [String: Reveal]) {
        gimmicks.removeAll { Reveal.isTemplateGimmick($0.id) }
        // 前の版の「内カメで写す」が置いた文字の物も消す（内カメはなくした：2026-12-29）
        if things != nil { things?.removeAll { Reveal.isTemplateGimmick($0.id) } }
        items.removeAll { Reveal.isTemplateItem($0.id) }
        flags.removeAll { Reveal.isTemplateFlag($0) }
        for q in allQuestions {
            guard var r = all[q.id] else {
                // 出し方を読めなくなった謎（なくした虫眼鏡・前の版の「内カメで写す」など）は、最初から出す（出す仕掛けがないと詰むため）
                if q.appearsWhen == "show:\(q.id)" { setAppearsWhen(nil, for: q.id) }
                continue
            }
            if let roomStart {
                // 部屋の時刻は 1 つなので、氷なども部屋の始まりの時刻から数える
                if r.style == .clock, eras == nil { r = r.with(clock: ClockSetting(start: roomStart, hours: r.clock.hours, scene: r.clock.scene)) }
            } else if r.hours != nil {
                r = r.with(hours: .some(nil))
            }
            guard let p = q.place, place(p) != nil else {
                setAppearsWhen(nil, for: q.id)  // 場所がなくなったら、最初から出す
                continue
            }
            build(r, question: q, place: p)
        }
        refreshProps()  // カギなどのアイテムを作り直したあとに
        refreshTools()
    }

    private mutating func build(_ r: Reveal, question q: Question, place p: String) {
        let flag = "show:\(q.id)", key = "key:\(q.id)"
        let isFinale = q.id == finale.id
        setAppearsWhen(flag, for: q.id)
        flags.append(flag)

        // 前のターンが終わるまでは動かない。「今このターン」にすると、合言葉を先に当てたときに取り残されて詰む
        let turnIndex = turns.firstIndex { $0.questions.contains { $0.id == q.id } } ?? turns.count
        var conditions: [Condition] = turnIndex > 0 ? [.solved(.turn(turns[turnIndex - 1].id))] : []
        var actions: [Action] = [.effect(effect: r.style.effect, place: p)]
        let trigger: Trigger
        switch r.style {
        case .look: trigger = .lookAt(target: p, seconds: 2)
        case .rub: trigger = .rub(target: p, count: 3)
        case .approach: trigger = .approach(target: p, distance: 0.5)
        case .chest: trigger = .tap(target: p)
        case .clock: trigger = .setClock(target: p, start: r.clock.start, hours: r.clock.hours, scene: r.clock.scene)
            conditions.append(.has(item: ToolKind.clock.itemID))
            ensureToolItem(.clock)
        case .keyChest:
            trigger = .use(item: key, target: p)
            conditions.append(.has(item: key))
            actions.append(.take(item: key))
            buildKey(r, key: key, question: q, name: isFinale ? "宝箱のカギ" : "\(place(p)?.label ?? "")のカギ")
        case .megaphone:
            // 拡声器を持って唱える（言葉は、どれか 1 つを言えばよい）
            trigger = .speak(words: r.words)
            conditions.append(.has(item: ToolKind.megaphone.itemID))
            if r.facing { conditions.append(.lookingAt(target: p)) }
            ensureToolItem(.megaphone)
        default:
            // 道具を使う（使ってもなくならない）
            let tool = r.style.tool ?? .blacklight
            trigger = .use(item: tool.itemID, target: p)
            conditions.append(.has(item: tool.itemID))
            ensureToolItem(tool)
        }
        if let hours = r.hours { conditions.append(.roomTime(hours)) }
        if let model = r.model {
            gimmicks.append(Gimmick(id: "box:\(q.id)", title: "\(q.title)の場所に形を置く", trigger: .start,
                                    actions: [.show(place: p, what: .model(model))]))
        }
        actions += [.setFlag(flag: flag, value: true), .message(text: r.style.message)]
        gimmicks.append(Gimmick(id: flag, title: "\(q.title)を出す", trigger: trigger, conditions: conditions,
                                actions: actions, guide: r.guide.isEmpty ? nil : r.guide, hint: r.hint))
    }

    private mutating func buildKey(_ r: Reveal, key: String, question q: Question, name: String) {
        items.append(ItemDef(id: key, name: name, icon: "🗝️", model: "key"))
        let allowed = keySources(for: q.id).map(\.id)
        // 部屋に隠すカギ（置き場所がなくなっていたら隠さない）
        let room = r.keyPlace.flatMap { place($0) }?.id
        let sources = Array(r.keyFrom.filter { allowed.contains($0) }.prefix(Reveal.maxKeySources - (room == nil ? 0 : 1)))
        let count = sources.count + (room == nil ? 0 : 1)
        let pieces = count > 1 ? (0..<count).map { "piece:\(q.id):\($0 + 1)" } : []
        for (n, id) in pieces.enumerated() {
            items.append(ItemDef(id: id, name: "\(name)のかけら\(n + 1)", icon: "🧩", model: "card"))
        }
        for (n, source) in sources.enumerated() {
            gimmicks.append(Gimmick(id: "key:\(q.id):\(n + 1)", title: "\(question(source)?.title ?? "")でカギを渡す",
                                    trigger: .solved(.question(source)), actions: [.give(item: pieces.isEmpty ? key : pieces[n])]))
        }
        if let room {
            // 部屋のカギ（かけら）は、はじめから置いておき、タップすると拾える
            let item = pieces.last ?? key
            gimmicks.append(Gimmick(id: "box:\(q.id):key", title: "\(name)を部屋に隠す", trigger: .start,
                                    actions: [.show(place: room, what: .item(item))]))
            gimmicks.append(Gimmick(id: "key:\(q.id):room", title: "部屋で\(name)を拾う", trigger: .tap(target: room),
                                    actions: [.hide(place: room, what: .item(item)), .give(item: item),
                                              .effect(effect: .sparkle, place: room),
                                              .message(text: pieces.isEmpty ? "カギを見つけた！" : "カギのかけらを見つけた！")],
                                    hint: "部屋のどこかに、カギが かくれているよ"))
        }
        if !pieces.isEmpty {
            gimmicks.append(Gimmick(id: "join:\(q.id)", title: "かけらを合わせてカギにする", trigger: .combine(items: pieces, ordered: false),
                                    actions: pieces.map { .take(item: $0) } + [.give(item: key), .message(text: "かけらが合わさって、カギになった！")]))
        }
    }
}
