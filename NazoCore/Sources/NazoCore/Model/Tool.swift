import Foundation

/// 道具。持って部屋の場所に使うと、何かが起きる。カギと違い、使ってもなくならない（何度でも使える）。
/// 使っている道具は、遊ぶ人が最初から全部持っている（人の判断）。
/// 作るのはふつうのアイテムと仕掛け（use・give）なので、エンジンに特別な処理はない。
public enum ToolKind: String, CaseIterable, Sendable {
    case blacklight
    case mirror
    /// 部屋の氷・影・日めくりに使い、針を進めて時間を変える（TimeGimmick）
    case clock
    /// 光を結ぶ（場所を結ぶ）ときに使う
    case airPen

    public var itemID: String { "tool:\(rawValue)" }

    public var name: String {
        switch self {
        case .blacklight: "ブラックライト"
        case .mirror: "手鏡"
        case .clock: "ふしぎな時計"
        case .airPen: "空中ペン"
        }
    }

    public var emoji: String {
        switch self {
        case .blacklight: "🟣"
        case .mirror: "🪞"
        case .clock: "🕰️"
        case .airPen: "🖊️"
        }
    }

    /// 道具で何ができるか（作る人向け）
    public var use: String {
        switch self {
        case .blacklight: "見えないインクで書かれた文字を照らす"
        case .mirror: "鏡文字（反対向きの文字）を映して読む"
        case .clock: "氷・影・日めくりの 時間を進める"
        case .airPen: "解いた謎の光を、空中に線を引いて結ぶ"
        }
    }

    /// 地図に出す、なぞめいたことば（やり方は言わない）
    var guide: String {
        switch self {
        case .blacklight: "なにも 書かれていない 紙。でも かすかに インクの においが…"
        case .mirror: "読めない 字が ならんでいる。反対の 世界の ことば…？"
        case .clock: ClockSetting().guide
        case .airPen: ""
        }
    }

    /// ヒントを開いたときのやり方
    var hint: String { "持ち物の「\(name)」を、ここで 使ってみよう" }

    /// 使ったときのことば
    var message: String {
        switch self {
        case .blacklight: "ライトを当てると、文字が 光って 浮かんだ！ 謎があらわれた！"
        case .mirror: "鏡に映すと、文字が 読めた！ 謎があらわれた！"
        case .clock: "時が 動いた！ 謎があらわれた！"
        case .airPen: "空中ペンで 線を 引いた！"
        }
    }

    public var item: ItemDef { ItemDef(id: itemID, name: name, icon: emoji) }

    /// いつでも使える道具：どのコースでも最初から持っていて、どこに使っても、まちがいに数えない（人の判断）
    public var anytime: Bool { self == .airPen }

    public init?(itemID: String) {
        guard itemID.hasPrefix("tool:") else { return nil }
        self.init(rawValue: String(itemID.dropFirst("tool:".count)))
    }
}

extension Course {
    /// このコースで使っている道具（謎の出し方・場所を結ぶ）
    public var toolsInUse: [ToolKind] {
        let used = Set(gimmicks.flatMap { g -> [String] in
            var ids: [String] = []
            if case .use(let item, _) = g.trigger { ids.append(item) }
            if case .setClock = g.trigger { ids.append(ToolKind.clock.itemID) }
            if case .sequence(let steps, _)? = g.memory {
                for case .use(let item, _) in steps { ids.append(item) }
            }
            return ids
        })
        // 部屋の時刻を変えるのは、時計
        return ToolKind.allCases.filter { used.contains($0.itemID) || ($0 == .clock && roomStart != nil) }
    }

    /// 道具のアイテムがなければ足す
    mutating func ensureToolItem(_ tool: ToolKind) {
        if item(tool.itemID) == nil { items.append(tool.item) }
    }

    /// 道具を使うコースでは、道具を全部、遊ぶ人が最初から持っている（はじめに渡す仕掛けを作る）。
    /// 1 つも使わなくなったら、道具のアイテムと渡す仕掛けを消す
    public mutating func refreshTools() {
        // なくした道具（前の版の虫眼鏡など）は消す
        items.removeAll { $0.id.hasPrefix("tool:") && ToolKind(itemID: $0.id) == nil }
        gimmicks.removeAll { g in
            g.id.hasPrefix("tool:") && ToolKind(rawValue: String(g.id.dropFirst(5).prefix { $0 != ":" })) == nil
        }
        // 道具を 1 つでも使うコースでは、道具は全部はじめから持っている（使わない道具も持たせる）。
        // どの道具を使うかを考えるのも謎のうち（合わない使い方は 3 回でゲームオーバー）
        let any = !toolsInUse.isEmpty
        for tool in ToolKind.allCases {
            let id = "tool:\(tool.rawValue):start"
            gimmicks.removeAll { $0.id.hasPrefix("tool:\(tool.rawValue):") && $0.id != id }
            guard any || tool.anytime else {
                gimmicks.removeAll { $0.id == id }
                items.removeAll { $0.id == tool.itemID }
                continue
            }
            ensureToolItem(tool)
            if gimmick(id) == nil {
                gimmicks.append(Gimmick(id: id, title: "はじめから\(tool.name)を持っている", trigger: .start,
                                        actions: [.give(item: tool.itemID)]))
            }
        }
    }
}
