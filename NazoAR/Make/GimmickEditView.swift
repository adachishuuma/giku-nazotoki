import NazoCore
import SwiftUI

/// 作る画面 C：仕掛けカード。「もし〔▾〕とき、いつ〔▾〕したら、どうなる〔▾〕」の穴埋め。
struct GimmickEditView: View {
    var model: EditorModel
    var gimmickID: String

    var body: some View {
        if let g = model.gimmick(gimmickID) {
            GimmickForm(model: model, gimmick: g)
        } else {
            ContentUnavailableView("この仕掛けはありません", systemImage: "questionmark")
        }
    }
}

/// 部品を編集するシートの中身
struct PartEditing: Identifiable {
    let id = UUID()
    var family: PartFamily
    var object: [String: JSONValue]
    var isNew: Bool
    var save: ([String: JSONValue]?) -> Void
}

private struct GimmickForm: View {
    var model: EditorModel
    @Binding var gimmick: Gimmick
    @State private var editing: PartEditing?
    @State private var trial: GimmickTester.Result?

    var body: some View {
        let c = model.course
        Form {
            Section("仕掛け") {
                TextField("名前", text: $gimmick.title)
                Toggle("何度でも動く", isOn: Binding(get: { gimmick.repeat == .always }, set: { gimmick.repeat = $0 ? .always : .once }))
            }

            Section {
                VStack(alignment: .leading, spacing: 12) {
                    row("もし") {
                        ForEach(gimmick.conditions.indices, id: \.self) { i in
                            chip(PartCatalog.summary(JSONValue.from(gimmick.conditions[i]), family: .condition, course: c), color: .purple) {
                                edit(.condition, JSONValue.from(gimmick.conditions[i])) { o in
                                    if let o, let v = try? JSONValue.build(Condition.self, from: o) { gimmick.conditions[i] = v }
                                    else if o == nil { gimmick.conditions.remove(at: i) }
                                }
                            }
                        }
                        addChip { newPart(.condition) { if let v = try? JSONValue.build(Condition.self, from: $0) { gimmick.conditions.append(v) } } }
                        Text(gimmick.conditions.isEmpty ? "（いつでも）" : "のとき、")
                    }
                    row("いつ") {
                        chip(PartCatalog.summary(JSONValue.from(gimmick.trigger), family: .trigger, course: c), color: PlayStyle.blue) {
                            edit(.trigger, JSONValue.from(gimmick.trigger), deletable: false) { o in
                                if let o, let v = try? JSONValue.build(Trigger.self, from: o) { gimmick.trigger = v }
                            }
                        }
                        Text("したら、")
                    }
                    row("記憶") {
                        if let m = gimmick.memory {
                            chip(PartCatalog.summary(JSONValue.from(m), family: .memory, course: c), color: .teal) {
                                edit(.memory, JSONValue.from(m)) { o in
                                    if let o { gimmick.memory = try? JSONValue.build(Memory.self, from: o) } else { gimmick.memory = nil }
                                }
                            }
                        } else {
                            addChip { newPart(.memory) { gimmick.memory = try? JSONValue.build(Memory.self, from: $0) } }
                            Text("（なし）").foregroundStyle(.secondary)
                        }
                    }
                    row("どうなる") {
                        ForEach(gimmick.actions.indices, id: \.self) { i in
                            chip(PartCatalog.summary(JSONValue.from(gimmick.actions[i]), family: .action, course: c), color: PlayStyle.gold) {
                                edit(.action, JSONValue.from(gimmick.actions[i])) { o in
                                    if let o, let v = try? JSONValue.build(Action.self, from: o) { gimmick.actions[i] = v }
                                    else if o == nil { gimmick.actions.remove(at: i) }
                                }
                            }
                        }
                        addChip { newPart(.action) { if let v = try? JSONValue.build(Action.self, from: $0) { gimmick.actions.append(v) } } }
                    }
                }
                .padding(.vertical, 6)
            } header: {
                Text("カード")
            } footer: {
                Text("空欄をタップしてメニューから選ぶ。")
            }

            Section {
                TextField("例：この壁を じーっと 見つめてみよう", text: Binding(
                    get: { gimmick.guide ?? "" }, set: { gimmick.guide = $0.isEmpty ? nil : $0 }
                ), axis: .vertical)
                .lineLimit(1...3)
            } header: {
                Text("仕掛けの場所に出すことば")
            } footer: {
                Text("遊ぶ人に、場所と、やることを伝えます。空なら何も出ません。")
            }

            Section {
                Button("▶︎ 試す") { trial = GimmickTester.run(gimmick, in: model.course) }
                if let t = trial {
                    Label(t.fired ? "動いた！" : "動かなかった", systemImage: t.fired ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(t.fired ? PlayStyle.greenText : PlayStyle.redText)
                    ForEach(Array(lines(t).enumerated()), id: \.offset) { _, line in
                        Text(line).font(PlayStyle.small)
                    }
                }
            } footer: {
                Text("条件を満たした状態で、今すぐ動かしてみます（AR なし）。")
            }
        }
        .navigationTitle(gimmick.title)
        .sheet(item: $editing) { e in
            NavigationStack {
                PartEditorView(family: e.family, object: e.object, course: model.course, isNew: e.isNew,
                               cancel: { editing = nil }) { result in
                    e.save(result)
                    editing = nil
                }
            }
        }
    }

    private func lines(_ t: GimmickTester.Result) -> [String] {
        var seen = Set<String>()
        return t.outputs.compactMap { o -> String? in
            switch o {
            case .action(let a, _, let p):
                let s = PartCatalog.summary(JSONValue.from(a), family: .action, course: model.course)
                return p.map { "・\(s)（\(Int($0 * 100))%）" } ?? "・\(s)"
            case .progress(_, let cur, let total): return "・途中 \(cur)/\(total)"
            case .solved(let id): return "・「\(model.course.question(id)?.title ?? model.course.turn(id)?.title ?? id)」が解けた"
            default: return nil
            }
        }.filter { seen.insert($0).inserted }
    }

    private func row(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary)
            FlowLayout(spacing: 6) { content() }
        }
    }

    private func chip(_ text: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("〔\(text)▾〕")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(color == PlayStyle.gold ? .black : .white)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(minHeight: PlayStyle.minTap)
                .background(color, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.borderless)
    }

    private func addChip(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("＋").font(.system(size: 16, weight: .bold)).frame(minWidth: PlayStyle.minTap, minHeight: PlayStyle.minTap)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.borderless)
    }

    private func edit(_ family: PartFamily, _ object: [String: JSONValue], deletable: Bool = true,
                      save: @escaping ([String: JSONValue]?) -> Void) {
        editing = PartEditing(family: family, object: object, isNew: !deletable, save: save)
    }

    private func newPart(_ family: PartFamily, add: @escaping ([String: JSONValue]) -> Void) {
        let first = PartCatalog.specs(family)[0].draft(course: model.course)
        editing = PartEditing(family: family, object: first, isNew: true) { if let o = $0 { add(o) } }
    }
}

/// 結果の並びを編集する（ターン・大謎の「解けたとき」）。
/// 編集のシートは、外側の Form に付ける（partEditorSheet）。Form の行に付けると、行が画面外に出たときに出なくなるため。
struct ActionListEditor: View {
    @Binding var actions: [Action]
    var course: Course
    @Binding var editing: PartEditing?

    var body: some View {
        ForEach(actions.indices, id: \.self) { i in
            Button(PartCatalog.summary(JSONValue.from(actions[i]), family: .action, course: course)) {
                editing = PartEditing(family: .action, object: JSONValue.from(actions[i]), isNew: false) { o in
                    if let o, let v = try? JSONValue.build(Action.self, from: o) { actions[i] = v } else if o == nil { actions.remove(at: i) }
                }
            }
        }
        .onDelete { actions.remove(atOffsets: $0) }
        .onMove { actions.move(fromOffsets: $0, toOffset: $1) }
        Button("＋ 結果を足す") {
            editing = PartEditing(family: .action, object: PartCatalog.actions[0].draft(course: course), isNew: true) { o in
                if let o, let v = try? JSONValue.build(Action.self, from: o) { actions.append(v) }
            }
        }
    }
}

extension View {
    /// 部品を編集するシート（ActionListEditor と組で使う）
    func partEditorSheet(_ editing: Binding<PartEditing?>, course: Course) -> some View {
        sheet(item: editing) { e in
            NavigationStack {
                PartEditorView(family: e.family, object: e.object, course: course, isNew: e.isNew,
                               cancel: { editing.wrappedValue = nil }) { result in
                    e.save(result)
                    editing.wrappedValue = nil
                }
            }
        }
    }
}

// MARK: - 部品 1 つの入力欄（部品の種類ごとのコードを書かず、メニューの説明から作る）

struct PartEditorView: View {
    var family: PartFamily
    @State var object: [String: JSONValue]
    private var givenCourse: Course
    var isNew: Bool
    /// その場でアイテムなどを足すために使う（コース一覧の行き先で渡す）
    @Environment(EditorModel.self) private var model: EditorModel?
    @State private var adding: QuickAdd?
    /// 足したものがすぐ選べるよう、いつも今のコースを見る
    private var course: Course { model?.course ?? givenCourse }
    /// nil は「消す」
    var done: ([String: JSONValue]?) -> Void
    var cancel: () -> Void

    init(family: PartFamily, object: [String: JSONValue], course: Course, isNew: Bool,
         cancel: @escaping () -> Void, done: @escaping ([String: JSONValue]?) -> Void) {
        self.cancel = cancel
        self.family = family
        _object = State(initialValue: object)
        givenCourse = course
        self.isNew = isNew
        self.done = done
    }

    private var spec: PartSpec? { PartCatalog.spec(family, object["kind"]?.string ?? "") }

    var body: some View {
        Form {
            Section {
                Picker("部品", selection: Binding(
                    get: { object["kind"]?.string ?? "" },
                    set: { k in if let s = PartCatalog.spec(family, k) { object = s.draft(course: course) } }
                )) {
                    ForEach(PartCatalog.specs(family)) { Text($0.name).tag($0.kind) }
                }
                if let spec { Text(spec.help).font(PlayStyle.small).foregroundStyle(.secondary) }
            }
            if let spec, !spec.fields.isEmpty {
                Section("中身") {
                    ForEach(spec.fields, id: \.key) { f in field(f) }
                }
            }
            if let error = buildError {
                Section { Text(error).foregroundStyle(PlayStyle.redText).font(PlayStyle.small) }
            }
            if !isNew {
                Section { Button("この部品を消す", role: .destructive) { done(nil) } }
            }
        }
        .sheet(item: $adding) { a in
            if let model { QuickAddView(model: model, add: a) }
        }
        .navigationTitle(family.label)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("やめる", action: cancel) }
            ToolbarItem(placement: .confirmationAction) {
                Button("決める") { done(object) }.disabled(buildError != nil)
            }
        }
    }

    /// アイテム・旗・数を選ぶ欄が空のままか（空のまま決めると、検証のエラーで先へ進めなくなる）
    private var hasEmptyChoice: Bool {
        (spec?.fields ?? []).contains { f in
            switch f.type {
            case .item, .flag, .counter: !f.optional && (object[f.key]?.string ?? "").isEmpty
            case .items: (object[f.key]?.strings ?? []).isEmpty
            case .what: object[f.key]?.object?["item"]?.string?.isEmpty ?? false
            case .slots: (object[f.key]?.object ?? [:]).values.contains { ($0.string ?? "").isEmpty }
            default: false
            }
        }
    }

    private var buildError: String? {
        if hasEmptyChoice { return "まだ埋まっていない所があります" }
        do {
            switch family {
            case .trigger: _ = try JSONValue.build(Trigger.self, from: object)
            case .condition: _ = try JSONValue.build(Condition.self, from: object)
            case .memory: _ = try JSONValue.build(Memory.self, from: object)
            case .action: _ = try JSONValue.build(Action.self, from: object)
            }
            return nil
        } catch {
            return "まだ埋まっていない所があります"
        }
    }

    // MARK: 入力欄

    private func string(_ key: String) -> Binding<String> {
        Binding(get: { object[key]?.string ?? "" }, set: { object[key] = .string($0) })
    }

    private func list(_ key: String) -> Binding<[String]> {
        Binding(get: { object[key]?.strings ?? [] }, set: { object[key] = .array($0.map(JSONValue.string)) })
    }

    @ViewBuilder
    private func field(_ f: PartField) -> some View {
        switch f.type {
        case .place:
            idPicker(f.label, string(f.key), course.places.map { ($0.id, $0.label) })
        case .item:
            idPicker(f.label, string(f.key), course.items.map { ($0.id, "\($0.icon) \($0.name)") })
            addButton(.item) { object[f.key] = .string($0) }
        case .question:
            idPicker(f.label, string(f.key), allQuestions)
        case .questionOrTurn:
            let key = object["turn"] != nil ? "turn" : "question"
            Picker(f.label, selection: Binding(
                get: { object[key]?.string ?? "" },
                set: { id in
                    object["question"] = nil
                    object["turn"] = nil
                    let asTurn = course.turn(id) != nil && object["kind"]?.string == "solved"
                    object[asTurn ? "turn" : "question"] = .string(id)
                }
            )) {
                ForEach(allQuestions + course.turns.map { ($0.id, "🔁 \($0.title)") }, id: \.0) { Text($0.1).tag($0.0) }
            }
        case .turn:
            idPicker(f.label, string(f.key), course.turns.map { ($0.id, $0.title) })
        case .flag:
            idPicker(f.label, string(f.key), course.flags.map { name in (name, course.question(ofTemplate: name).map { "「\($0.title)」が出た" } ?? name) })
            addButton(.flag) { object[f.key] = .string($0) }
        case .counter:
            idPicker(f.label, string(f.key), course.counters.map { ($0, $0) })
            addButton(.counter) { object[f.key] = .string($0) }
        case .text:
            TextField(f.label, text: string(f.key))
        case .number(let r):
            if f.optional {
                optionalNumber(f, r)
            } else {
                LabeledContent(f.label) {
                    TextField(f.label, value: Binding(
                        get: { object[f.key]?.number ?? r.lowerBound },
                        set: { object[f.key] = .number(min(max($0, r.lowerBound), r.upperBound)) }
                    ), format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                }
            }
        case .integer(let r):
            let v = Int(object[f.key]?.number ?? Double(r.lowerBound))
            Stepper("\(f.label)：\(v)", value: Binding(
                get: { v }, set: { object[f.key] = .number(Double($0)) }
            ), in: r)
        case .bool:
            if f.optional {
                Picker(f.label, selection: Binding(
                    get: { object[f.key]?.bool.map { $0 ? 1 : 0 } ?? 2 },
                    set: { object[f.key] = $0 == 2 ? nil : .bool($0 == 1) }
                )) {
                    Text("どちらでも").tag(2)
                    Text("正解のとき").tag(1)
                    Text("まちがいのとき").tag(0)
                }
            } else {
                Toggle(f.label, isOn: Binding(get: { object[f.key]?.bool ?? false }, set: { object[f.key] = .bool($0) }))
            }
        case .choice(let cs):
            Picker(f.label, selection: string(f.key)) {
                ForEach(cs, id: \.value) { Text($0.label).tag($0.value) }
            }
        case .places:
            orderedList(f.label, list(f.key), course.places.map { ($0.id, $0.label) })
        case .items:
            orderedList(f.label, list(f.key), course.items.map { ($0.id, "\($0.icon) \($0.name)") })
            addButton(.item) { object[f.key] = .array(((object[f.key]?.strings ?? []) + [$0]).map(JSONValue.string)) }
        case .tapSteps:
            orderedList(f.label, Binding(
                get: { (object[f.key]?.array ?? []).compactMap { $0.object?["target"]?.string } },
                set: { object[f.key] = .array($0.map { .object(["kind": .string("tap"), "target": .string($0)]) }) }
            ), course.places.map { ($0.id, $0.label) })
        case .what:
            whatField(f)
        case .slots:
            slotsField(f)
        }
    }

    private var allQuestions: [(String, String)] {
        course.turns.flatMap { $0.questions.map { ($0.id, $0.title) } } + [(course.finale.id, "🏁 大謎")]
    }

    private func idPicker(_ label: String, _ value: Binding<String>, _ options: [(String, String)]) -> some View {
        Picker(label, selection: value) {
            if options.isEmpty { Text("（まだありません）").tag("") }
            ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
        }
    }

    private func orderedList(_ label: String, _ value: Binding<[String]>, _ options: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(PlayStyle.small).foregroundStyle(.secondary)
            let names = Dictionary(uniqueKeysWithValues: options)
            ForEach(Array(value.wrappedValue.enumerated()), id: \.offset) { i, id in
                HStack {
                    Text("\(i + 1). \(names[id] ?? id)")
                    Spacer()
                    Button { value.wrappedValue.remove(at: i) } label: { Image(systemName: "minus.circle.fill").foregroundStyle(PlayStyle.red) }
                        .buttonStyle(.borderless)
                }
            }
            Menu("＋ 足す") {
                ForEach(options, id: \.0) { o in Button(o.1) { value.wrappedValue.append(o.0) } }
            }
        }
    }

    private func optionalNumber(_ f: PartField, _ r: ClosedRange<Double>) -> some View {
        HStack {
            Toggle(f.label, isOn: Binding(
                get: { object[f.key] != nil }, set: { object[f.key] = $0 ? .number(r.lowerBound) : nil }
            ))
            if object[f.key] != nil {
                TextField("", value: Binding(
                    get: { object[f.key]?.number ?? r.lowerBound },
                    set: { object[f.key] = .number(min(max($0, r.lowerBound), r.upperBound)) }
                ), format: .number)
                .keyboardType(.decimalPad)
                .frame(width: 70)
            }
        }
    }

    @ViewBuilder
    private func whatField(_ f: PartField) -> some View {
        let w = object[f.key]?.object ?? ["model": .string("box")]
        let kind = w.keys.first ?? "model"
        Picker("出す物の種類", selection: Binding(
            get: { kind },
            set: { k in
                let first: String = switch k {
                case "item": course.items.first?.id ?? ""
                case "question": allQuestions.first?.0 ?? ""
                default: "box"
                }
                object[f.key] = .object([k: .string(first)])
            }
        )) {
            Text("アイテム").tag("item")
            Text("謎カード").tag("question")
            Text("形").tag("model")
        }
        .pickerStyle(.segmented)
        let value = Binding(get: { w[kind]?.string ?? "" }, set: { object[f.key] = .object([kind: .string($0)]) })
        switch kind {
        case "item":
            idPicker("アイテム", value, course.items.map { ($0.id, "\($0.icon) \($0.name)") })
            addButton(.item) { object[f.key] = .object(["item": .string($0)]) }
        case "question": idPicker("謎カード", value, allQuestions)
        default: idPicker("形", value, PartCatalog.models.map { ($0.value, $0.label) })
        }
    }

    @ViewBuilder
    private func slotsField(_ f: PartField) -> some View {
        let map = object[f.key]?.object ?? [:]
        ForEach(map.keys.sorted(), id: \.self) { p in
            HStack {
                Text(course.place(p)?.label ?? p)
                Text("に")
                Picker("", selection: Binding(
                    get: { map[p]?.string ?? "" },
                    set: { var m = map; m[p] = .string($0); object[f.key] = .object(m) }
                )) {
                    if (map[p]?.string ?? "").isEmpty { Text("（選んでね）").tag("") }
                    ForEach(course.items, id: \.id) { Text("\($0.icon) \($0.name)").tag($0.id) }
                }
                .labelsHidden()
                Button { var m = map; m[p] = nil; object[f.key] = .object(m) } label: {
                    Image(systemName: "minus.circle.fill").foregroundStyle(PlayStyle.red)
                }
                .buttonStyle(.borderless)
            }
        }
        Menu("＋ 場所を足す") {
            ForEach(course.places.filter { map[$0.id] == nil }, id: \.id) { p in
                Button(p.label) {
                    var m = map
                    m[p.id] = .string(course.items.first?.id ?? "")
                    object[f.key] = .object(m)
                }
            }
        }
        // 作ったアイテムは、まだ選んでいない場所に入れる
        addButton(.item) { id in
            var m = object[f.key]?.object ?? [:]
            if let empty = m.keys.sorted().first(where: { (m[$0]?.string ?? "").isEmpty }) {
                m[empty] = .string(id)
                object[f.key] = .object(m)
            }
        }
    }

    /// 足りないものをその場で作るボタン
    @ViewBuilder
    private func addButton(_ kind: QuickAdd.Kind, created: @escaping (String) -> Void) -> some View {
        if model != nil {
            Button {
                adding = QuickAdd(kind: kind, created: created)
            } label: {
                Label(kind == .item ? "新しいアイテムを作る" : kind == .flag ? "新しい旗を作る" : "新しい数を作る",
                      systemImage: "plus.circle.fill")
            }
        }
    }
}

// MARK: - 折り返して並べる

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += lineHeight + spacing
                lineHeight = 0
            }
            x += size.width + spacing
            maxX = max(maxX, x)
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: min(maxX, width), height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, lineHeight: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += lineHeight + spacing
                lineHeight = 0
            }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
