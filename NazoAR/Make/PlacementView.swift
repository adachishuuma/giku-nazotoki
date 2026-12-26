import ARKit
import NazoCore
import SwiftUI

/// 作る画面 D：設置（AR）。置き方の切り替え、微調整ボタン、置いた物の一覧、ワールドマップ保存。
struct PlacementView: View {
    var model: EditorModel
    /// この置き場所を選んだ状態で開く（小問の画面から来たとき）
    var focus: String? = nil
    /// 手順の画面の中で使うとき：その置き場所だけを置く（選ぶメニュー・次へ・地図の保存を出さない）
    var locked = false
    /// 手順の画面の中で使うとき：地図の保存ボタンだけを出す
    var mapOnly = false
    @Environment(ARController.self) private var ar
    @Environment(CourseStore.self) private var store
    @State private var selected: String?
    @State private var mode: PlaceMode = .surface
    @State private var forwardCm: Double = 30
    @State private var message: String?
    @State private var naming = false
    @State private var newLabel = ""
    @State private var saving = false

    var body: some View {
        // カメラとパネルを重ねずに上下に分ける。照準（カメラの真ん中）がいつも見え、置かれる場所とも合う（朝陽）
        VStack(spacing: 0) {
            ZStack {
                if ar.isSupported {
                    ARContainerView(controller: ar)
                    Crosshair(active: false)
                } else {
                    Color(.secondarySystemBackground)
                    Text("AR は実機で動きます。\nここでは置き場所の名前と置き方だけ決められます。")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
                VStack(spacing: 6) {
                    status
                    // 手順の画面では、上の見出しに謎の名前が出ているので重ねて出さない
                    if !locked { current }
                    if let message { BannerView(text: message) }
                    Spacer(minLength: 0)
                }
                .padding(10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            panel
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(.systemBackground))
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)  // カメラを見る広さを残す
        .navigationTitle(locked || mapOnly ? "" : "設置")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            ar.makeScreens += 1
            ar.mode = .make
            ar.eventsEnabled = false
            ar.onTapPlace = { id in selected = id }
            ar.start(course: model.course, worldMap: ar.isRunning ? nil : store.worldMap(model.course.id))
            if let focus { selected = focus }
            if selected == nil {
                selected = model.course.places.first { !ar.placedIDs.contains($0.id) && $0.transform == Place.identity }?.id
                    ?? model.course.places.first?.id
            }
            ar.showMarkers(selected: selected)
            updatePreview()
        }
        .onChange(of: selected) { ar.showMarkers(selected: selected) }
        .onChange(of: mode) { updatePreview() }
        .onChange(of: forwardCm) { updatePreview() }
        .onChange(of: model.course.places) {
            ar.setCourse(model.course)
            ar.showMarkers(selected: selected)
        }
        .onChange(of: selected) {
            // もう置いてある置き場所なら、その置き方を表示する（まだなら今の置き方のまま）
            if let id = selected, ar.placedIDs.contains(id), let p = model.course.place(id) { mode = p.mode }
        }
        .onDisappear {
            ar.makeScreens = max(ar.makeScreens - 1, 0)
            // 次の設置の画面がもう開いていれば、そちらの設定を残す
            guard ar.makeScreens == 0 else { return }
            ar.placementPreview = nil
            ar.onTapPlace = nil
            ar.mode = .play
        }
        .alert("新しい置き場所", isPresented: $naming) {
            TextField("名前（例 本棚の2段目）", text: $newLabel)
            Button("足す") {
                let id = model.addPlace(label: newLabel.isEmpty ? "置き場所" : newLabel)
                newLabel = ""
                ar.setCourse(model.course)
                selected = id
            }
            Button("やめる", role: .cancel) {}
        }
    }

    private var status: some View {
        HStack {
            switch ar.tracking {
            case .normal: Badge(text: "追跡 ふつう", color: PlayStyle.green)
            case .limited(let r): Badge(text: "追跡 \(r)", color: PlayStyle.gold, textColor: .black)
            case .unavailable: Badge(text: "追跡なし")
            }
            Badge(text: mapText)
            Spacer()
        }
    }

    private var mapText: String {
        switch ar.mappingStatus {
        case .mapped: "地図 OK"
        case .extending: "地図 もう少し"
        case .limited: "地図 少ない"
        default: "地図 なし"
        }
    }

    @ViewBuilder
    private var panel: some View {
        if mapOnly {
            mapPanel
        } else {
            placePanel
        }
    }

    /// 地図の保存だけ（手順の最後）
    private var mapPanel: some View {
        VStack(spacing: 10) {
            Text("部屋全体をゆっくり見回してね。左上が「地図 OK」になったら保存できます。")
                .font(PlayStyle.small).frame(maxWidth: .infinity, alignment: .leading)
            Text("置いた場所 \(ar.placedIDs.count) / \(model.course.places.count)")
                .font(PlayStyle.small.weight(.bold)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(saving ? "保存中…" : "部屋の地図を保存") { saveMap() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(saving || !ar.isSupported)
        }
    }

    private var placePanel: some View {
        VStack(spacing: 8) {
            if !locked {
            HStack {
                Menu {
                    ForEach(model.course.places, id: \.id) { p in
                        Button {
                            selected = p.id
                        } label: {
                            Label(menuLabel(p), systemImage: ar.placedIDs.contains(p.id) ? "checkmark.circle.fill" : "circle")
                        }
                    }
                    Button("＋ 新しい置き場所") { naming = true }
                } label: {
                    Label(selected.flatMap { model.course.place($0)?.label } ?? "置き場所を選ぶ", systemImage: "mappin")
                        .font(.system(size: 15, weight: .bold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text("\(ar.placedIDs.count)/\(model.course.places.count) 置いた").font(PlayStyle.small).foregroundStyle(.secondary)
            }
            }
            Picker("置き方", selection: $mode) {
                Text("面").tag(PlaceMode.surface)
                Text("前方").tag(PlaceMode.forward)
                Text("手元").tag(PlaceMode.hand)
            }
            .pickerStyle(.segmented)
            Text(modeHelp).font(PlayStyle.small).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            if mode == .forward {
                Stepper("前方 \(Int(forwardCm))cm", value: $forwardCm, in: 10...200, step: 10)
            }
            placeState
            Button(selectedIsPlaced ? "ここに置き直す" : "ここに置く") { place() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(selected == nil)
            if locked {
                EmptyView()
            } else if selectedIsPlaced, let next = nextUnplaced {
                Button("次へ：「\(next.label)」を置く ›") { selected = next.id }
                    .font(PlayStyle.body.bold())
                    .buttonStyle(TextButtonStyle())
            } else if selectedIsPlaced, ar.isSupported {
                Text("全部置けたら、下の「部屋の地図を保存」を押そう")
                    .font(PlayStyle.small).foregroundStyle(PlayStyle.goldText)
            }
            // 微調整は、置いたあとにだけ使える
            if selectedIsPlaced {
            HStack(spacing: 6) {
                nudge("↑", "上") { ar.nudge(id: $0, up: 0.01) }
                nudge("↓", "下") { ar.nudge(id: $0, up: -0.01) }
                nudge("前", "前") { ar.nudge(id: $0, forward: 0.01) }
                nudge("後", "後ろ") { ar.nudge(id: $0, forward: -0.01) }
                nudge("←", "左") { ar.nudge(id: $0, right: -0.01) }
                nudge("→", "右") { ar.nudge(id: $0, right: 0.01) }
            }
            }
            if !locked {
                Button(saving ? "保存中…" : "部屋の地図を保存") { saveMap() }
                    .buttonStyle(.bordered)
                    .disabled(saving || !ar.isSupported)
            }
        }
    }

    /// 今どの置き場所に、何を置いているか（画面の上に大きく出す）
    @ViewBuilder
    private var current: some View {
        if !mapOnly, let id = selected, let p = model.course.place(id) {
            let items = CreationGuide.contents(of: id, in: model.course)
            VStack(alignment: .leading, spacing: 4) {
                Text("いま置いている場所").font(.caption2.bold()).foregroundStyle(PlayStyle.goldText)
                Text("📍 \(p.label)").font(.headline)
                if items.isEmpty {
                    Text("まだ何も結び付いていません（小問の画面で、この置き場所を選んでね）")
                        .font(PlayStyle.small).foregroundStyle(.secondary)
                } else {
                    ForEach(items, id: \.self) { Text($0).font(PlayStyle.small) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func menuLabel(_ p: Place) -> String {
        let first = model.course.turns.flatMap(\.questions).first { $0.place == p.id }?.title
            ?? (model.course.finale.place == p.id ? "大謎" : nil)
        return first.map { "\(p.label)（\($0)）" } ?? p.label
    }

    private var nextUnplaced: Place? {
        model.course.places.first { $0.id != selected && !ar.placedIDs.contains($0.id) }
    }

    private var selectedIsPlaced: Bool {
        selected.map { ar.placedIDs.contains($0) } ?? false
    }

    /// 選んだ置き場所の様子と、今置けるか
    private var placeState: some View {
        HStack(spacing: 6) {
            if selectedIsPlaced {
                Label("置いてあります（青い玉が目印）", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(PlayStyle.greenText)
            } else {
                Label("まだ置いていません", systemImage: "circle.dashed")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if ar.isSupported {
                if ar.canPlaceNow {
                    Text(mode == .hand ? "置けます" : "黄色の輪の所に置きます").foregroundStyle(PlayStyle.goldText)
                } else {
                    Text(mode == .surface ? "面を探しています…" : "ゆっくり映してね").foregroundStyle(.secondary)
                }
            }
        }
        .font(PlayStyle.small.weight(.bold))
    }

    private func updatePreview() {
        ar.placementPreview = (mode, Float(forwardCm / 100))
    }

    private var modeHelp: String {
        switch mode {
        case .surface: "画面の真ん中に見える面（机・壁・床）に置く"
        case .forward: "カメラの前方の空中に置く（棚の奥など）"
        case .hand: "今のスマホの位置に置く（机の下・裏など）"
        }
    }

    private func nudge(_ icon: String, _ label: String, _ action: @escaping (String) -> [Double]?) -> some View {
        Button {
            guard let id = selected, let t = action(id) else { return }
            model.update { c in if let i = c.places.firstIndex(where: { $0.id == id }) { c.places[i].transform = t } }
        } label: {
            Text(icon).font(.system(size: 16, weight: .bold)).frame(maxWidth: .infinity, minHeight: PlayStyle.minTap)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel("\(label)に1cm")
    }

    private func place() {
        guard let id = selected else { return }
        if !ar.isSupported {
            model.update { c in if let i = c.places.firstIndex(where: { $0.id == id }) { c.places[i].mode = mode } }
            flash("置き方を「\(modeLabel)」にしました")
            return
        }
        guard let t = ar.placeAnchor(id: id, mode: mode, forwardMeters: Float(forwardCm / 100)) else {
            flash(mode == .surface ? "面が見つかりません。ゆっくり映してね" : "置けませんでした")
            return
        }
        model.update { c in
            if let i = c.places.firstIndex(where: { $0.id == id }) {
                c.places[i].transform = t
                c.places[i].mode = mode
            }
        }
        flash("✓「\(model.course.place(id)?.label ?? id)」を置きました")
    }

    private var modeLabel: String {
        switch mode {
        case .surface: "面"
        case .forward: "前方"
        case .hand: "手元"
        }
    }

    private func saveMap() {
        guard ar.canSaveMap else {
            flash("部屋をもう少し映して")
            return
        }
        saving = true
        Task { @MainActor in
            defer { saving = false }
            do {
                let room = try await ar.captureRoom()
                try store.saveRoom(map: room.map, snapshot: room.snapshot, for: model.course.id)
                try store.save(model.course)
                model.dirty = false
                flash("部屋の地図を保存しました")
            } catch {
                flash("保存できませんでした。もう一度試してね")
            }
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
