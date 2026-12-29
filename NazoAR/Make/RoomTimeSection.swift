import NazoCore
import SwiftUI

// 作る画面の「時間で変わる部屋」（決まりは NazoCore の RoomTime）

/// コースを直す画面の欄：部屋の時間のオン・オフ、時刻か時代か、時間で姿が変わる物と持ち物の一覧
struct RoomTimeSection: View {
    var model: EditorModel
    var delete: (TimeProp) -> Void

    var body: some View {
        let course = model.course
        Section {
            Toggle(isOn: Binding(
                get: { course.roomStart != nil },
                set: { on in model.update { $0.setRoomStart(on ? $0.eras?.firstIndex(of: 0) ?? 8 : nil) } }
            )) { Label("時計で 部屋の時間を 変えられる", systemImage: "sun.and.horizon.fill") }
            if let start = course.roomStart {
                Picker("変えるもの", selection: Binding(
                    get: { course.eras != nil }, set: { era in model.update { $0.setEras(era ? Course.defaultEras : nil) } }
                )) {
                    Text("時刻（朝〜夜）").tag(false)
                    Text("時代（昔〜未来）").tag(true)
                }
                .pickerStyle(.segmented)
                if let eras = course.eras {
                    DisclosureGroup("使う時代（\(eras.count)つ）") { eraChips(eras) }
                }
                HourPicker(course: course, title: "はじめ", hour: start) { h in model.update { $0.setRoomStart(h) } }
                ForEach(course.timeProps) { p in
                    NavigationLink(value: EditRoute.prop(p.id)) {
                        HStack(spacing: 12) {
                            Text((p.change?.looks ?? p.looks).map(\.emoji).joined(separator: "→")).font(.title3).lineLimit(1).minimumScaleFactor(0.5)
                                .frame(maxWidth: 130, alignment: .leading)
                            Text(p.name).font(.headline)
                        }
                        .padding(.vertical, 4)
                    }
                    .swipeToDelete { delete(p) }
                }
                Button { model.addProp() } label: { Label("時間で 姿が変わる物を 足す", systemImage: "plus.circle.fill") }
                ForEach(course.itemChanges ?? []) { c in
                    let a = course.item(c.item), b = course.item(c.into)
                    NavigationLink(value: EditRoute.itemChange(c.id)) {
                        Text("🎒 \(a?.icon ?? "")\(a?.name ?? "") → \(b?.icon ?? "")\(b?.name ?? "")").font(.headline).padding(.vertical, 4)
                    }
                }
                Button { model.addItemChange() } label: { Label("時間で 変わる持ち物を 足す", systemImage: "plus.circle.fill") }
            }
        } header: {
            Text("時間で変わる部屋")
        } footer: {
            Text(course.roomStart == nil
                 ? "オンにすると、遊ぶ人が 持ち物の🕰️時計で、部屋を 朝や夜、100年前や 100年後に できるようになります。"
                 : "・物ごとに、時間ごとの 姿を 決められます。「昔に したことが 未来に のこる」物も 作れます。\n・それぞれの謎の「謎の出し方」で、動く時間も 決められます。\n・時刻と時代を 切り替えると、決めた時間は 近い時間に 移ります。時代では「ふしぎな時計」（氷など）の出し方は 使えないので 外れます。\n・オフにすると、謎に付けた 時間の決まりは 消えます。")
        }
    }

    private func eraChips(_ eras: [Int]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(Course.eraChoices, id: \.self) { y in
                let on = eras.contains(y)
                Button {
                    model.update { $0.setEras(on ? eras.filter { $0 != y } : eras + [y]) }
                } label: {
                    Text(Course.eraLabel(y)).font(.subheadline.bold()).foregroundStyle(on ? .black : .primary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(on ? PlayStyle.gold : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                // 「いま」は外せない。2〜6 つまで
                .disabled(y == 0 || !Course.eraCount.contains(eras.count + (on ? -1 : 1)))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

/// 時間で姿が変わる物 1 つ：名前・場所・時間ごとの姿の表・過去にしたことが残る変化
struct PropEditView: View {
    var model: EditorModel
    var propID: String
    @Environment(ARController.self) private var ar

    private static let emojis = ["🌱", "🌷", "🌻", "🥀", "🌳", "🍂", "🪵", "🥚", "🐣", "🐔", "🐱", "🦉", "🦇", "👻", "🧱", "🏚️", "🪨", "🚪", "🕳️", "📦", "🕯️", "💡", "🔥", "🧊", "💧", "🍞", "📕", "🖼️", "🗿", "⭐️"]

    /// どちらの表か
    private enum Table { case before, after }

    var body: some View {
        if let prop = current {
            let course = model.course
            Form {
                Section("物の名前と 場所") {
                    TextField("例：花びん", text: Binding(get: { current?.name ?? "" }, set: { v in edit { $0.name = v } }))
                    let placed = CreationGuide.isPlaced(prop.place, course: course, ar: ar)
                    NavigationLink(value: EditRoute.placement(prop.place)) {
                        Label(placed ? "置いた場所を直す（AR）" : "部屋に置く（AR）", systemImage: placed ? "checkmark.circle.fill" : "mappin.and.ellipse")
                            .foregroundStyle(placed ? PlayStyle.greenText : PlayStyle.goldText)
                    }
                }
                looks(.before, prop.looks)
                changeSection(prop, course)
                if let c = prop.change { looks(.after, c.looks) }
                Section {
                    NavigationLink("アイテムを 作る・名前を 変える", value: EditRoute.details)
                } footer: {
                    Text("「拾えるもの」には、「カギの宝箱」のカギや、ここで作ったアイテムを えらべます。")
                }
            }
            .navigationTitle(prop.name.isEmpty ? "時間で変わる物" : prop.name)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: 姿の表

    @ViewBuilder
    private func looks(_ table: Table, _ list: [TimeLook]) -> some View {
        ForEach(list.indices, id: \.self) { i in look(table, i, list) }
        Section {
            Button { addLook(table, list) } label: { Label(table == .before ? "姿を 足す" : "したあとの 姿を 足す", systemImage: "plus.circle.fill") }
                .disabled(list.count >= min(TimeProp.maxLooks, model.course.timeValues.count))
        } footer: {
            Text("それぞれの姿は、次の姿の時間に なるまで 続きます。")
        }
    }

    private func look(_ table: Table, _ i: Int, _ list: [TimeLook]) -> some View {
        let l = list[i], course = model.course
        return Section {
            HourPicker(course: course, title: "いつから", hour: l.from, except: Set(list.map(\.from))) { h in editLook(table, i) { $0.from = h } }
            HStack {
                Text("見た目")
                Spacer()
                TextField("絵文字", text: lookText(table, i, \.emoji, limit: 2)).multilineTextAlignment(.trailing).font(.title).frame(width: 110)
                Menu {
                    ForEach(Self.emojis, id: \.self) { e in Button(e) { editLook(table, i) { $0.emoji = e } } }
                } label: { Image(systemName: "face.smiling").font(.title2).frame(width: 44, height: 44) }
                    .accessibilityLabel("絵文字を えらぶ")
            }
            TextField("タップしたときの ことば（例：花びらに「3」と書いてある）", text: lookText(table, i, \.text), axis: .vertical).lineLimit(1...3)
            itemPicker("拾えるもの", none: "なし", l.item) { v in editLook(table, i) { $0.item = v } }
            if list.count > 1 {
                Button("この姿を消す", role: .destructive) { editLooks(table) { $0.remove(at: i) } }
            }
        } header: {
            Text("\(table == .after ? "したあと：" : "")\(l.emoji) \(course.table(list).hours(of: i).map(course.timeLabel) ?? course.timeLabel(l.from))")
                .font(.headline).textCase(nil)
        }
    }

    private func itemPicker(_ title: String, none: String, _ item: String?, _ set: @escaping (String?) -> Void) -> some View {
        Picker(title, selection: Binding(get: { item }, set: { set($0) })) {
            Text(none).tag(String?.none)
            ForEach(model.course.plainItems, id: \.id) { Text("\($0.icon) \($0.name)").tag(Optional($0.id)) }
        }
    }

    // MARK: 過去にしたことが未来に残る

    private func changeSection(_ prop: TimeProp, _ course: Course) -> some View {
        Section {
            Toggle("あることを すると 姿が変わる", isOn: Binding(
                get: { prop.change != nil },
                set: { on in
                    edit { p in
                        // はじめは、今の表を写しておく
                        p.change = on ? PropChange(hours: course.exampleHours, text: "壁に「7」と 書いた！", looks: p.looks.map { TimeLook(from: $0.from, emoji: $0.emoji, text: $0.text) }) : nil
                    }
                }
            ))
            if let c = prop.change {
                HoursPicker(course: course, hours: c.hours) { h in edit { $0.change?.hours = h } }
                itemPicker("すること", none: "タップする", c.item) { v in edit { $0.change?.item = v } }
                if c.item != nil {
                    Toggle("使うと なくなる", isOn: Binding(get: { c.takes }, set: { v in edit { $0.change?.takes = v } }))
                }
                TextField("したときの ことば", text: Binding(get: { current?.change?.text ?? "" }, set: { v in edit { $0.change?.text = v } }), axis: .vertical)
                Picker("これで 出てくる謎", selection: Binding(
                    get: { course.question(shownBy: propID)?.id }, set: { q in model.update { $0.setQuestion(q, shownBy: propID) } }
                )) {
                    Text("なし").tag(String?.none)
                    ForEach(course.allQuestions, id: \.id) { Text($0.title).tag(Optional($0.id)) }
                }
            }
        } header: {
            Text("昔に したことが 未来に のこる")
        } footer: {
            Text(prop.change == nil ? "例：100年前の壁に 字を書くと、100年後に 字の石が 拾える。昔に タネを植えると、未来に 木が 育つ。"
                 : "下の「したあと」の姿に、時間ごとの けっかを 書こう。")
        }
    }

    // MARK: 書きかえる

    private var current: TimeProp? { model.course.timeProps.first { $0.id == propID } }

    private func list(_ table: Table) -> [TimeLook] { (table == .before ? current?.looks : current?.change?.looks) ?? [] }

    private func lookText(_ table: Table, _ i: Int, _ key: WritableKeyPath<TimeLook, String>, limit: Int? = nil) -> Binding<String> {
        Binding(
            get: { let l = list(table); return l.indices.contains(i) ? l[i][keyPath: key] : "" },
            set: { v in editLook(table, i) { $0[keyPath: key] = limit.map { String(v.suffix($0)) } ?? v } }
        )
    }

    private func addLook(_ table: Table, _ list: [TimeLook]) {
        // いちばん長く続いている姿の、まんなかの時間に足す
        let t = model.course.table(list), n = model.course.timeValues.count
        let spans = list.indices.compactMap { i in t.hours(of: i).map { h in (h.from, (h.to - h.from + n) % n + 1) } }
        guard let longest = spans.max(by: { $0.1 < $1.1 }), longest.1 > 1 else { return }
        var from = (longest.0 + longest.1 / 2) % n
        // 最初の姿は、書いてある時間より前から続いていることがある
        if list.contains(where: { $0.from == from }) { from = model.course.timeValues.first { x in !list.contains { $0.from == x } } ?? from }
        editLooks(table) { $0.append(TimeLook(from: from, emoji: "✨")) }
    }

    private func editLook(_ table: Table, _ i: Int, _ change: (inout TimeLook) -> Void) {
        editLooks(table) { if $0.indices.contains(i) { change(&$0[i]) } }
    }

    private func editLooks(_ table: Table, _ change: (inout [TimeLook]) -> Void) {
        edit { p in
            if table == .before { change(&p.looks) } else if var c = p.change {
                change(&c.looks)
                p.change = c
            }
        }
    }

    private func edit(_ change: (inout TimeProp) -> Void) {
        guard var p = current else { return }
        change(&p)
        model.update { $0.setProp(p) }
    }
}

/// 時間で変わる持ち物 1 つ（例：さびた箱 → 昔にもどすと開いて、カギになる）
struct ItemChangeEditView: View {
    var model: EditorModel
    var changeID: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let c = current {
            Form {
                Section {
                    picker("持ち物", c.item) { v in edit { $0.item = v } }
                    HoursPicker(course: model.course, hours: c.hours) { h in edit { $0.hours = h } }
                    picker("これに 変わる", c.into) { v in edit { $0.into = v } }
                    TextField("変わったときの ことば", text: Binding(get: { current?.text ?? "" }, set: { v in edit { $0.text = v } }), axis: .vertical)
                } footer: {
                    Text(c.item == c.into ? "同じ物には 変わりません。ちがう物を えらんでね。" : "持っているとき、部屋を「\(model.course.timeLabel(c.hours))」に すると 変わります。")
                        .foregroundStyle(c.item == c.into ? PlayStyle.redText : .secondary)
                }
                Section { NavigationLink("アイテムを 作る・名前を 変える", value: EditRoute.details) }
                Section {
                    Button("この変化を 消す", role: .destructive) {
                        dismiss()
                        model.update { $0.removeItemChange(changeID) }
                    }
                }
            }
            .navigationTitle("時間で変わる持ち物")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var current: ItemChange? { model.course.itemChanges?.first { $0.id == changeID } }

    private func picker(_ title: String, _ item: String, _ set: @escaping (String) -> Void) -> some View {
        Picker(title, selection: Binding(get: { item }, set: { set($0) })) {
            ForEach(model.course.plainItems, id: \.id) { Text("\($0.icon) \($0.name)").tag($0.id) }
        }
    }

    private func edit(_ change: (inout ItemChange) -> Void) {
        guard var c = current else { return }
        change(&c)
        model.update { $0.setItemChange(c) }
    }
}
