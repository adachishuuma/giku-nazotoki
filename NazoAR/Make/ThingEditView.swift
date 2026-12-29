import NazoCore
import PhotosUI
import SwiftUI

/// 作る画面：物を置く・物のふるまい（screens.md「作る画面：M8」）。
/// 見た目（素材・自分の絵・文字）とふるまい（写り方・動き方・向く・動く道・しゃべる・持たせる）を分けて選ぶ。
struct ThingEditView: View {
    var model: EditorModel
    /// 直す物（なしなら新しく作る）
    var thingID: String?
    @Environment(CourseStore.self) private var store
    @State private var current: String?
    @State private var pick: PhotosPickerItem?

    private var index: Int? { current.flatMap { id in model.course.things?.firstIndex { $0.id == id } } }
    private var thing: Thing? { index.map { model.course.things![$0] } }

    var body: some View {
        Form {
            if let t = thing {
                lookSection(t)
                placeSection(t)
                visibilitySection(t)
                motionSection(t)
                routeSection(t)
                talkSection(t)
                Section {
                    Button("この物を消す", role: .destructive) {
                        guard let id = current else { return }
                        model.update { $0.things?.removeAll { $0.id == id } }
                        current = nil
                    }
                }
            } else {
                Section {
                    Text("見た目を選ぶと、物ができます。").foregroundStyle(.secondary)
                    assetGrid { asset in create(ThingLook(asset: asset.rawValue), label: asset.label) }
                    Button("文字だけの板") { create(ThingLook(text: "もじ"), label: "文字の板") }
                } header: {
                    Text("① 見た目を選ぶ")
                }
            }
        }
        .navigationTitle(thing?.label ?? "物を置く")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if current == nil { current = thingID } }
        .onChange(of: pick) { _, item in loadImage(item) }
    }

    // MARK: 見た目

    private func lookSection(_ t: Thing) -> some View {
        Section {
            TextField("名前（例：部屋を横切る猫）", text: bind(\.label))
            HStack {
                ThingPreview(thing: t, courseID: model.course.id).frame(width: 64, height: 64)
                VStack(alignment: .leading) {
                    Text(t.look.asset.flatMap { ThingAsset(rawValue: $0)?.label } ?? (t.look.image != nil ? "自分の絵" : "文字だけ"))
                    Text("大きさ \(String(format: "%.2f", t.effectiveSize))m").font(PlayStyle.small).foregroundStyle(.secondary)
                }
            }
            assetGrid { asset in update { $0.look.asset = asset.rawValue; $0.look.image = nil } }
            PhotosPicker(selection: $pick, matching: .images) { Label("自分の絵・写真を使う", systemImage: "photo") }
            TextField("板に書く文字（なしでもよい）", text: Binding(
                get: { t.look.text ?? "" }, set: { v in update { $0.look.text = v.isEmpty ? nil : v } }))
            Slider(value: Binding(get: { t.effectiveSize }, set: { v in update { $0.size = (v * 100).rounded() / 100 } }),
                   in: Validator.thingSizeRange) { Text("大きさ") }
        } header: {
            Text("見た目")
        }
    }

    private func assetGrid(_ choose: @escaping (ThingAsset) -> Void) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 8) {
            ForEach(ThingAsset.allCases, id: \.self) { a in
                Button { choose(a) } label: {
                    VStack(spacing: 2) {
                        Text(ThingArt.emoji(a)).font(.system(size: 30))
                        Text(a.label).font(.system(size: 11))
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.borderless)
            }
        }
    }

    // MARK: 置き場所

    private func placeSection(_ t: Thing) -> some View {
        Section {
            Picker("はじめにいる所", selection: bind(\.place)) {
                ForEach(model.course.places.filter { $0.align == nil }, id: \.id) { Text($0.label).tag($0.id) }
            }
            NavigationLink(value: EditRoute.placement(t.place)) {
                Label("この置き場所を部屋に置く（AR）", systemImage: "arkit")
            }
            Button("新しい置き場所を作る") {
                let pid = model.newID("p")
                model.update {
                    $0.places.append(Place(id: pid, label: "\(t.label)の場所", mode: .hand))
                    if let i = $0.things?.firstIndex(where: { $0.id == t.id }) { $0.things![i].place = pid }
                }
            }
        } header: {
            Text("置く所")
        } footer: {
            Text("置き場所を手元に置くと、物はそこに立ちます。")
        }
    }

    // MARK: 写り方

    private func visibilitySection(_ t: Thing) -> some View {
        let v = t.behavior.effectiveVisibility
        return Section {
            Picker("写り方", selection: Binding(get: { v }, set: { x in update { $0.behavior.visibility = x == .normal ? nil : x } })) {
                ForEach(ThingVisibility.allCases.filter { $0 != .hidden }, id: \.self) { Text($0.label).tag($0) }
            }
            Grid(alignment: .center, horizontalSpacing: 18, verticalSpacing: 4) {
                GridRow {
                    Text("画面"); Text("外カメの写真"); Text("内カメの写真")
                }
                .font(PlayStyle.small).foregroundStyle(.secondary)
                GridRow {
                    mark(v.onScreen); mark(v.inPhoto(.back)); mark(v.inPhoto(.front))
                }
            }
            .frame(maxWidth: .infinity)
            if v.inPhoto(.front) {
                Picker("内カメでの左右", selection: Binding(get: { t.behavior.effectiveMirror },
                                                     set: { x in update { $0.behavior.mirror = x } })) {
                    Text("読めるように直す").tag(MirrorMode.readable)
                    Text("鏡文字").tag(MirrorMode.mirrored)
                }
            }
            Toggle("はじめは部屋にいない", isOn: Binding(get: { t.behavior.visibility == .hidden },
                                                 set: { on in update { $0.behavior.visibility = on ? .hidden : nil } }))
        } header: {
            Text("写り方")
        } footer: {
            Text("「写真だけ」は画面には出ず、撮ると写る。「内カメだけ」は背を向けて内カメで撮ると写る。")
        }
    }

    private func mark(_ on: Bool) -> some View {
        Text(on ? "○" : "✕").font(.system(size: 18, weight: .bold)).foregroundStyle(on ? PlayStyle.greenText : PlayStyle.redText)
    }

    // MARK: 動き方・向く

    private func motionSection(_ t: Thing) -> some View {
        Section("動き方・向き") {
            Picker("動き方", selection: Binding(get: { t.behavior.effectiveMotion },
                                              set: { x in update { $0.behavior.motion = x == ThingMotion.none ? nil : x } })) {
                ForEach(ThingMotion.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            Picker("向く", selection: Binding(get: { t.behavior.effectiveFacing },
                                            set: { x in update { $0.behavior.facing = x == .player ? nil : x } })) {
                ForEach(ThingFacing.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            if t.behavior.effectiveFacing == .place {
                Picker("向く置き場所", selection: Binding(get: { t.behavior.facingPlace ?? "" },
                                                    set: { x in update { $0.behavior.facingPlace = x.isEmpty ? nil : x } })) {
                    Text("（なし）").tag("")
                    ForEach(model.course.places, id: \.id) { Text($0.label).tag($0.id) }
                }
            }
        }
    }

    // MARK: 動く道

    private func routeSection(_ t: Thing) -> some View {
        let places = t.behavior.route?.places ?? []
        return Section {
            ForEach(Array(places.enumerated()), id: \.offset) { i, id in
                HStack {
                    Text("\(i + 1). \(model.course.place(id)?.label ?? id)")
                    Spacer()
                    Button {
                        update { th in
                            var p = th.behavior.route?.places ?? []
                            p.remove(at: i)
                            th.behavior.route = p.isEmpty ? nil : ThingRoute(places: p, speed: th.behavior.route?.speed, loop: th.behavior.route?.loop)
                        }
                    } label: { Image(systemName: "minus.circle.fill").foregroundStyle(PlayStyle.red) }
                    .buttonStyle(.borderless)
                }
            }
            Menu("＋ 通る置き場所を足す") {
                ForEach(model.course.places.filter { $0.align == nil }, id: \.id) { p in
                    Button(p.label) {
                        update { th in
                            var r = th.behavior.route ?? ThingRoute(places: [], speed: ThingRoute.defaultSpeed)
                            r.places = (r.places ?? []) + [p.id]
                            th.behavior.route = r
                        }
                    }
                }
            }
            if let r = t.behavior.route {
                Stepper("速さ：\(String(format: "%.1f", r.speed ?? ThingRoute.defaultSpeed)) m/秒", value: Binding(
                    get: { r.speed ?? ThingRoute.defaultSpeed }, set: { v in update { $0.behavior.route?.speed = v } }), in: 0...3, step: 0.1)
                Toggle("繰り返す", isOn: Binding(get: { r.loop ?? false }, set: { v in update { $0.behavior.route?.loop = v } }))
            }
        } header: {
            Text("動く道")
        } footer: {
            Text("置き場所を順に選ぶと、その順に歩く（本棚 → 机 → 窓）。速さ 0 は一瞬で移る。")
        }
    }

    // MARK: しゃべる・持たせる

    private func talkSection(_ t: Thing) -> some View {
        Section("しゃべる・持たせる") {
            TextField("吹き出しの文（なしでもよい）", text: Binding(
                get: { t.behavior.speech ?? "" }, set: { v in update { $0.behavior.speech = v.isEmpty ? nil : v } }))
            Picker("持たせるアイテム", selection: Binding(get: { t.behavior.holdItem ?? "" },
                                                  set: { x in update { $0.behavior.holdItem = x.isEmpty ? nil : x } })) {
                Text("（なし）").tag("")
                ForEach(model.course.items.filter { $0.id != cameraItemID }, id: \.id) { Text("\($0.icon) \($0.name)").tag($0.id) }
            }
            TextField("持たせる札の文字（例：首輪の文字）", text: Binding(
                get: { t.behavior.holdText ?? "" }, set: { v in update { $0.behavior.holdText = v.isEmpty ? nil : v } }))
        }
    }

    // MARK: 書き換え

    private func create(_ look: ThingLook, label: String) {
        let id = model.newID("t")
        // はじめは、手元に置く新しい置き場所に立てる
        let pid = model.newID("p")
        model.update {
            $0.places.append(Place(id: pid, label: "\(label)の場所", mode: .hand))
            $0.things = ($0.things ?? []) + [Thing(id: id, label: label, look: look, place: pid)]
        }
        current = id
    }

    private func update(_ change: @escaping (inout Thing) -> Void) {
        guard let id = current else { return }
        model.update { c in
            guard let i = c.things?.firstIndex(where: { $0.id == id }) else { return }
            change(&c.things![i])
        }
    }

    private func bind<V>(_ key: WritableKeyPath<Thing, V>) -> Binding<V> {
        Binding(get: { thing![keyPath: key] }, set: { v in update { $0[keyPath: key] = v } })
    }

    private func loadImage(_ item: PhotosPickerItem?) {
        guard let item else { return }
        let courseID = model.course.id
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
                  let name = store.writeImage(image, prefix: "thing", for: courseID) else { return }
            update { $0.look.image = name; $0.look.asset = nil }
            pick = nil
        }
    }
}

/// 物の小さな絵（作る画面用）
struct ThingPreview: View {
    var thing: Thing
    var courseID: String
    @Environment(CourseStore.self) private var store

    var body: some View {
        if let img = ThingArt.image(for: thing.look, behavior: thing.behavior, loader: { store.image(courseID, $0) }) {
            Image(uiImage: img).resizable().scaledToFit()
        } else {
            Image(systemName: "questionmark.square.dashed").resizable().scaledToFit().foregroundStyle(.secondary)
        }
    }
}
