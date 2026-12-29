import Foundation

/// 部屋に置くメモ。拾うと持ち物に入り、いつでも読める（例：「小問A　黒き光を当てると…」）。
/// 謎そのものではなく、どの道具を使うか・どこを見るかの手がかりに使う。
/// データはアイテム（id が memo: で始まる ItemDef の text と place）に持たせ、
/// 置く・拾う仕掛けは refreshMemos がいつも作り直す（仕掛けを手で書かない）。
extension Course {
    public static let memoPrefix = "memo:"
    /// メモの形（アプリが紙の形で出す）
    public static let memoModel = "memo"

    /// メモのアイテムか
    public static func isMemo(_ itemID: String) -> Bool { itemID.hasPrefix(memoPrefix) }

    /// メモの仕掛けか（作る画面の「自分で組み立てた仕掛け」には出さない）
    public static func isMemoGimmick(_ id: String) -> Bool { id.hasPrefix(memoPrefix) }

    /// この謎に付けたメモ（id は memo:<謎の id>:<番号>）
    public func memos(of questionID: String) -> [ItemDef] {
        items.filter { $0.id.hasPrefix("\(Self.memoPrefix)\(questionID):") }
    }

    /// このメモを付けた謎
    public func question(ofMemo id: String) -> Question? {
        guard Self.isMemo(id) else { return nil }
        let rest = id.dropFirst(Self.memoPrefix.count)
        guard let colon = rest.lastIndex(of: ":") else { return nil }
        return question(String(rest[..<colon]))
    }

    /// 全部のメモ
    public var memos: [ItemDef] { items.filter { Self.isMemo($0.id) } }

    /// メモを足す。置き場所は別に作って渡す
    @discardableResult
    public mutating func addMemo(to questionID: String, text: String, place: String?) -> String {
        let used = Set(items.map(\.id))
        var n = 1
        while used.contains("\(Self.memoPrefix)\(questionID):\(n)") { n += 1 }
        let id = "\(Self.memoPrefix)\(questionID):\(n)"
        items.append(ItemDef(id: id, name: "メモ", icon: "📝", model: Self.memoModel, text: text, place: place))
        refreshMemos()
        return id
    }

    public mutating func setMemoText(_ id: String, _ text: String) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].text = text
        refreshMemos()
    }

    /// メモを消す。置き場所も、ほかで使っていなければ消す
    public mutating func removeMemo(_ id: String) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let place = items[i].place
        items.remove(at: i)
        refreshMemos()  // メモの仕掛けを先に消してから、置き場所が使われているかを見る
        if let place, !isPlaceUsed(place) { places.removeAll { $0.id == place } }
    }

    /// メモの例。謎の出し方で使う道具に合わせる
    public func memoExample(for questionID: String) -> String {
        let title = question(questionID)?.title ?? "謎"
        switch reveal(of: questionID)?.style {
        case .blacklight: return "\(title)　黒き光を当てると、見えない文字が浮かぶ"
        case .mirror: return "\(title)　鏡にうつせば、さかさの言葉も読める"
        case .chest, .keyChest: return "\(title)　宝箱のカギは、どこかにかくれている"
        case .look: return "\(title)　じっと見つめると、何かが見える"
        case .rub: return "\(title)　ほこりをはらうと…"
        default: return "\(title)　光と光を、空に描いた線で結べ"
        }
    }

    /// メモの置く・拾う仕掛けを、今のメモに合わせて作り直す。
    /// 謎がなくなったメモは消す。置き場所がなくなったメモは、置かない（持ち物にも入らない）
    public mutating func refreshMemos() {
        let questionIDs = Set(allQuestions.map(\.id))
        items.removeAll { item in
            guard Self.isMemo(item.id) else { return false }
            let rest = item.id.dropFirst(Self.memoPrefix.count)
            guard let colon = rest.lastIndex(of: ":") else { return true }
            return !questionIDs.contains(String(rest[..<colon]))
        }
        gimmicks.removeAll { Self.isMemoGimmick($0.id) }
        // 前の版で作ったメモも、紙の形にそろえる
        for i in items.indices where Self.isMemo(items[i].id) { items[i].model = Self.memoModel }
        for m in memos {
            guard let p = m.place, place(p) != nil else { continue }
            let text = m.text ?? ""
            gimmicks.append(Gimmick(id: "\(m.id):put", title: "メモを置く", trigger: .start,
                                    actions: [.show(place: p, what: .item(m.id))]))
            gimmicks.append(Gimmick(id: "\(m.id):pick", title: "メモを拾う", trigger: .tap(target: p),
                                    actions: [.hide(place: p, what: .item(m.id)), .give(item: m.id),
                                              .haptic(style: .light),
                                              .message(text: text.isEmpty ? "メモを拾った" : "メモを拾った：「\(text)」")],
                                    hint: "部屋のどこかに、メモが落ちているよ"))
        }
    }

    func isPlaceUsed(_ id: String) -> Bool {
        allQuestions.contains { $0.place == id }
            || items.contains { $0.place == id }
            || timeProps.contains { $0.place == id }
            || gimmicks.contains { g in g.trigger.target == id || g.actions.contains { $0.place == id } }
    }
}
