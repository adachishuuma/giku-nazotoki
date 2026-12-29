import Foundation

/// 大謎のひな形「場所を結ぶ」。
/// 解いた小問の光（置き場所）を、決めた順にタップすると、光る線で結ばれて部屋に形が浮かぶ。
/// 浮かんだ形を大謎の答えにすると、「謎があった場所」そのものが伏線になる。
/// 作るのはふつうの仕掛け（順番の記憶＋線を引く）なので、エンジンに特別な処理はない。
public struct Trail: Equatable, Sendable {
    /// 結ぶ順の小問 ID
    public var order: [String]
    /// 最後に最初の場所へ戻って、線を閉じる
    public var close: Bool
    /// 結べたときに出すことば
    public var message: String
    /// 空中ペン（道具）を持っているときだけ結べる
    public var pen: Bool
    /// このターンに合わせて結ぶ。nil なら、結ぶ小問を全部解いたら結べる。
    /// ヒントの言葉があるターン（例：小問の答えをつなぐと「つなげろ」）なら、そのターンの小問を全部解いたら結べ、
    /// 浮かぶ文字がそのターンの答えになる。ヒントの言葉がないターンなら、そのターンの答えが合ったら結べる
    public var afterTurn: String?
    /// 結べたときに、線の終わりに浮かぶ文字（大謎の答えにする）。空なら出さない
    public var revealText: String

    public init(order: [String], close: Bool = false, message: String? = nil, pen: Bool = false,
                afterTurn: String? = nil, revealText: String = "") {
        self.order = order
        self.close = close
        self.message = message ?? Self.defaultMessage
        self.pen = pen
        self.afterTurn = afterTurn
        self.revealText = revealText
    }

    /// 一部だけ変えたもの
    public func with(order: [String]? = nil, close: Bool? = nil, pen: Bool? = nil,
                     afterTurn: String?? = nil, revealText: String? = nil) -> Trail {
        Trail(order: order ?? self.order, close: close ?? self.close, message: message, pen: pen ?? self.pen,
              afterTurn: afterTurn ?? self.afterTurn, revealText: revealText ?? self.revealText)
    }

    public static let defaultMessage = "光が 線で つながった！ 何かの 形に 見える…"
    /// 結ぶのに要る小問の数（2 つでは線 1 本で、形にならない）
    public static let minCount = 3
    /// 大謎の問題文の例
    public static let examplePrompt = "解いた謎の光を、答えの 五十音順に タップしよう。部屋に 浮かんだ形が 答えだ！"
}

extension Course {
    static let trailID = "trail:connect"

    /// 今の「場所を結ぶ」。作っていなければ nil
    public var trail: Trail? {
        guard let g = gimmick(Self.trailID), case .sequence(let steps, _)? = g.memory else { return nil }
        let order = steps.compactMap { step in step.target.flatMap { p in trailCandidates.first { $0.place == p }?.id } }
        var close = false
        var message = Trail.defaultMessage
        let pen = steps.contains { if case .use = $0 { true } else { false } }
        var revealText = ""
        for a in g.actions {
            if case .drawLines(_, let c) = a { close = c }
            if case .message(let m) = a { message = m }
            if case .showText(let t, _, _, _) = a { revealText = t }
        }
        var afterTurn = g.conditions.lazy.compactMap { c -> String? in if case .solved(.turn(let t)) = c { t } else { nil } }.first
        // ヒントの言葉のターンは、そのターンの小問を全部解いたら結べる形で作っている
        let solvedQs = Set(g.conditions.compactMap { c -> String? in if case .solved(.question(let q)) = c { q } else { nil } })
        if afterTurn == nil, let t = turns.first(where: { $0.clue != nil && !$0.questions.isEmpty && Set($0.questions.map(\.id)) == solvedQs }) {
            afterTurn = t.id
        }
        return Trail(order: order, close: close, message: message, pen: pen, afterTurn: afterTurn, revealText: revealText)
    }

    /// 結べる小問：置き場所があり、ほかの小問と場所が重ならないもの（同じ場所だと、どの光か分からない）
    public var trailCandidates: [Question] {
        let qs = turns.flatMap(\.questions).filter { $0.place.flatMap { place($0) } != nil }
        return qs.filter { q in qs.filter { $0.place == q.place }.count == 1 }
    }

    /// 「場所を結ぶ」を決める。nil ならやめる。結べる小問が足りなければ false（作らない）
    @discardableResult
    public mutating func setTrail(_ trail: Trail?) -> Bool {
        gimmicks.removeAll { $0.id == Self.trailID }
        defer { refreshTools() }
        guard let trail else { return true }
        let ok = Set(trailCandidates.map(\.id))
        var seen: Set<String> = []
        let qs = trail.order.filter { ok.contains($0) && seen.insert($0).inserted }.compactMap { question($0) }
        guard qs.count >= Trail.minCount else { return false }
        let places = qs.compactMap(\.place)
        let text = trail.revealText.trimmingCharacters(in: .whitespacesAndNewlines)
        let pen = ToolKind.airPen.itemID
        // 空中ペンなら「ペンを使う」、なければ「タップ」で結ぶ
        let step: (String) -> Trigger = { trail.pen ? .use(item: pen, target: $0) : .tap(target: $0) }
        // ターンの答え（例：「つなげろ」）が合ったら、またはそのターンがなければ、結ぶ小問を全部解いたら
        let afterTurn = trail.afterTurn.flatMap { turn($0) }
        var conditions: [Condition]
        if let t = afterTurn, t.clue != nil {
            // ヒントの言葉が分かったら（そのターンの小問を全部解いたら）結べる。浮かぶ文字が、そのターンの答え
            conditions = t.questions.map { .solved(.question($0.id)) }
        } else if let t = afterTurn {
            conditions = [.solved(.turn(t.id))]
        } else {
            conditions = qs.map { .solved(.question($0.id)) }
        }
        if trail.pen {
            ensureToolItem(.airPen)
            conditions.append(.has(item: pen))
        }
        gimmicks.append(Gimmick(
            id: Self.trailID,
            title: trail.pen ? "空中ペンで、解いた謎の光を順に結ぶ" : "解いた謎の光を順にタップして、線で結ぶ",
            trigger: step(places[0]),
            // 結ぶ小問を全部解いてから（光が全部そろってから）
            conditions: conditions,
            memory: .sequence(steps: places.map(step), resetOnMiss: true),
            actions: [.drawLines(places: places, close: trail.close), .haptic(style: .success)]
                + (text.isEmpty ? [] : [.showText(text: text, place: places.last!, style: .glow)])
                + [.message(text: trail.message)],
            hint: trail.pen ? "空中ペンを 持って、大謎の 問題文の 順番どおりに 光へ 使ってみよう"
                : "大謎の 問題文の 順番どおりに、解いた謎の光を タップしてみよう"
        ))
        return true
    }

    /// 小問を消した・場所を変えたあとに、結べなくなった小問を外す（足りなくなったら、やめる）
    public mutating func refreshTrail() {
        guard let t = trail else { return }
        setTrail(t)
    }
}
