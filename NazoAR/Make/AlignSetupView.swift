import NazoCore
import PhotosUI
import SwiftUI

/// 作る画面：そろう絵の設置（screens.md「そろう絵の設置」）。
/// 1 視点を決める → 2 絵を選ぶ → 3 破片を作る → 4 確かめる。破片の置き方は NazoCore が計算する。
struct AlignSetupView: View {
    var model: EditorModel
    /// 直すそろう絵の置き場所（なしなら新しく作る）
    var placeID: String?
    @Environment(ARController.self) private var ar
    @Environment(CourseStore.self) private var store
    @State private var current: String?
    @State private var step = 1
    @State private var kind = Kind.text
    @State private var text = "ひだり"
    @State private var label = "そろう絵の視点"
    @State private var pick: PhotosPickerItem?
    @State private var message: String?

    enum Kind: String, CaseIterable, Identifiable {
        case text = "文字"
        case image = "絵"
        var id: String { rawValue }
    }

    private var place: Place? { current.flatMap { model.course.place($0) } }
    private var art: AlignArt { place?.align ?? AlignArt(text: text) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if ar.isSupported {
                    ARContainerView(controller: ar)
                    Crosshair(active: false)
                } else {
                    Color(.secondarySystemBackground)
                    Text("AR は実機で動きます。\nここでは絵と破片の数だけ決められます。")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
                VStack {
                    if let message { BannerView(text: message) }
                    Spacer()
                    if step == 4 { offsetBadge }
                }
                .padding(10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            ScrollView {
                panel.padding(.horizontal, 14).padding(.vertical, 10)
            }
            .frame(maxHeight: 330)
            .background(Color(.systemBackground))
        }
        .navigationTitle("そろう絵の設置")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            ar.makeScreens += 1
            ar.mode = .make
            ar.eventsEnabled = false
            let id = model.course.id
            ar.alignImageLoader = { [weak store] name in store?.image(id, name) }
            ar.start(course: model.course, worldMap: ar.isRunning ? nil : store.worldMap(model.course.id))
            current = placeID
            if let p = place {
                label = p.label
                if let a = p.align {
                    kind = a.image != nil ? .image : .text
                    text = a.text ?? text
                }
                step = 2
            }
        }
        .onChange(of: model.course.places) { ar.setCourse(model.course) }
        .onChange(of: pick) { loadPick() }
        .onDisappear {
            ar.makeScreens = max(ar.makeScreens - 1, 0)
            guard ar.makeScreens == 0 else { return }
            ar.mode = .play
        }
    }

    // MARK: ページ

    @ViewBuilder private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("", selection: $step) {
                Text("1 視点").tag(1)
                Text("2 絵").tag(2)
                Text("3 破片").tag(3)
                Text("4 確かめる").tag(4)
            }
            .pickerStyle(.segmented)
            .disabled(place == nil)
            switch step {
            case 1: viewpointPage
            case 2: artPage
            case 3: piecesPage
            default: checkPage
            }
        }
    }

    private var viewpointPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("見せたい立ち位置に立ち、スマホを向けて押してね。そこから撮ったときだけ、破片がそろう")
                .font(PlayStyle.small).foregroundStyle(.secondary)
            TextField("名前（例 本棚の前の視点）", text: $label).textFieldStyle(.roundedBorder)
            Button(place == nil ? "ここを視点にする" : "ここを視点にし直す") { setViewpoint() }
                .buttonStyle(PrimaryButtonStyle(color: PlayStyle.gold, textColor: .black))
                .disabled(ar.isSupported && ar.tracking != .normal)
            if ar.isSupported && ar.tracking != .normal {
                Text("ゆっくり動かして、部屋を映してね").font(PlayStyle.small).foregroundStyle(.secondary)
            }
        }
    }

    private var artPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("", selection: $kind) {
                ForEach(Kind.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            if kind == .text {
                TextField("そろうと読める文字（例 ひだり）", text: $text).textFieldStyle(.roundedBorder)
                Button("この文字にする") {
                    updateArt { $0.text = text.trimmingCharacters(in: .whitespaces); $0.image = nil; $0.aspect = nil }
                    step = 3
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            } else {
                PhotosPicker(selection: $pick, matching: .images) {
                    Label("写真から絵を選ぶ", systemImage: "photo")
                }
                .buttonStyle(.bordered)
            }
            preview
        }
    }

    private var piecesPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            Stepper("破片の数　\(art.pieces)", value: binding(\.pieces), in: Validator.alignPiecesRange)
            Picker("破片の写り方", selection: Binding(get: { art.visibility ?? .normal },
                                                  set: { v in updateArt { $0.visibility = v == .normal ? nil : v } })) {
                ForEach(ThingVisibility.allCases.filter { $0 != .hidden }, id: \.self) { Text($0.label).tag($0) }
            }
            HStack {
                Text("近い方 \(String(format: "%.1f", art.depthMin))m")
                Slider(value: binding(\.depthMin), in: 0.2...4.5, step: 0.1)
            }
            HStack {
                Text("遠い方 \(String(format: "%.1f", art.depthMax))m")
                Slider(value: binding(\.depthMax), in: 0.5...5, step: 0.1)
            }
            HStack {
                Text("絵の広さ \(Int(art.spanDeg))°")
                Slider(value: binding(\.spanDeg), in: Validator.alignSpanRange, step: 1)
            }
            if art.depthMin >= art.depthMax {
                Text("近い方を、遠い方より小さくしてね").font(PlayStyle.small).foregroundStyle(PlayStyle.red)
            }
            Button("破片を作り直す（並びを変える）") { updateArt { $0.seed += 1 } }
                .buttonStyle(.bordered)
            Button("次：確かめる") { step = 4 }.buttonStyle(PrimaryButtonStyle())
        }
        .font(.subheadline)
    }

    private var checkPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("視点から見ると、こう見える。視点に立つと本物の破片が 1 枚にそろい、少し横へ動くとばらばらになる")
                .font(PlayStyle.small).foregroundStyle(.secondary)
            preview
            if !model.course.gimmicks.contains(where: { if case .aligned(let a) = $0.trigger { a == current } else { false } }) {
                Button("そろったら謎を出す仕掛けを作る") { addGimmick() }
                    .buttonStyle(PrimaryButtonStyle(color: PlayStyle.gold, textColor: .black))
            } else {
                Label("そろったときの仕掛けがある", systemImage: "checkmark.circle.fill").foregroundStyle(PlayStyle.green)
            }
        }
    }

    /// 視点から見た見た目（計算どおりなら、元の絵そのもの）
    @ViewBuilder private var preview: some View {
        if let image = AlignArtImage.image(for: art, loader: { store.alignImage(model.course.id, $0) }) {
            Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 110)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .frame(maxWidth: .infinity)
        }
    }

    /// 視点からのずれ（確かめるとき）
    private var offsetBadge: some View {
        TimelineView(.periodic(from: .now, by: 0.3)) { _ in
            if let p = place, let shot = ar.currentShot(), let o = PhotoMath.offset(from: p, shot: shot) {
                let ok = PhotoMath.isFromViewpoint(p, shot: shot)
                Badge(text: ok ? "✓ そろう位置（\(String(format: "%.2f", o.distance))m・\(Int(o.angle))°）"
                          : "視点まで \(String(format: "%.2f", o.distance))m・向きのずれ \(Int(o.angle))°",
                      color: ok ? PlayStyle.green : .black.opacity(0.6), textColor: .white)
            }
        }
    }

    // MARK: 変える

    private func binding<V>(_ key: WritableKeyPath<AlignArt, V>) -> Binding<V> {
        Binding(get: { art[keyPath: key] }, set: { v in updateArt { $0[keyPath: key] = v } })
    }

    private func updateArt(_ change: (inout AlignArt) -> Void) {
        guard let id = current else { return }
        model.update { c in
            guard let i = c.places.firstIndex(where: { $0.id == id }) else { return }
            var a = c.places[i].align ?? AlignArt(text: text)
            change(&a)
            c.places[i].align = a
        }
    }

    private func setViewpoint() {
        let name = label.trimmingCharacters(in: .whitespaces).isEmpty ? "そろう絵の視点" : label
        let id = current ?? model.addPlace(label: name)
        current = id
        let transform: [Double]
        if ar.isSupported {
            guard let t = ar.uprightCameraTransform() else {
                flash("ゆっくり動かしてから押してね")
                return
            }
            transform = t
        } else {
            transform = Place.translation(0, 1.3, 0)
        }
        model.update { c in
            guard let i = c.places.firstIndex(where: { $0.id == id }) else { return }
            c.places[i].label = name
            c.places[i].mode = .hand
            c.places[i].transform = transform
            if c.places[i].align == nil { c.places[i].align = AlignArt(text: text, seed: Int.random(in: 1...9999)) }
        }
        ensureCamera()
        ar.setCourse(model.course)
        if ar.isSupported { ar.placeViewpoint(id: id, transform: transform) }
        flash("✓ 視点にしました")
        step = 2
    }

    /// 写真を使うので、カメラのアイテムと、はじめに渡す仕掛けを用意する
    private func ensureCamera() {
        model.update { c in
            if c.item(cameraItemID) == nil { c.items.append(ItemDef(id: cameraItemID, name: "カメラ", icon: "📷")) }
            let given = (c.gimmicks.flatMap(\.actions) + c.turns.flatMap(\.onSolved)).contains(.give(item: cameraItemID))
            if !given {
                c.gimmicks.append(Gimmick(id: "g_camera", title: "カメラを持って始める", trigger: .start,
                                          actions: [.give(item: cameraItemID), .message(text: "カメラを 手に入れた")]))
            }
        }
    }

    private func addGimmick() {
        guard let id = current else { return }
        let gid = model.newID("g")
        model.update { c in
            c.gimmicks.append(Gimmick(id: gid, title: "\(label)でそろう", trigger: .aligned(art: id),
                                      actions: [.tagPhoto(tag: "答えの印"), .message(text: "かけらが そろって 文字になった！")],
                                      guide: "正しい場所に 立てば…"))
        }
        flash("✓ 仕掛けを作りました。仕掛けの画面で、謎を出す結果を足してね")
    }

    private func loadPick() {
        guard let pick else { return }
        Task { @MainActor in
            guard let data = try? await pick.loadTransferable(type: Data.self), let image = UIImage(data: data),
                  let name = store.writeAlignImage(image, for: model.course.id) else {
                flash("絵を読めませんでした")
                return
            }
            updateArt {
                $0.image = name
                $0.text = nil
                $0.aspect = Double(image.size.width / max(image.size.height, 1))
            }
            step = 3
        }
    }

    private func flash(_ text: String) {
        message = text
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            if message == text { message = nil }
        }
    }
}
