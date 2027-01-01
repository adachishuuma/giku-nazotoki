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
    /// 地図を保存できたとき（手順の画面では、次のページへ進む）
    var onMapSaved: (() -> Void)? = nil
    @Environment(ARController.self) private var ar
    @Environment(CourseStore.self) private var store
    @State private var selected: String?
    /// 置き方は「手元」（今のスマホの位置）だけにした。面に置くと、机と床を取りちがえてずれることがあったため
    private let mode: PlaceMode = .hand
    @State private var message: String?
    @State private var naming = false
    @State private var newLabel = ""
    @State private var saving = false
    /// 置き方・微調整を開いている
    @State private var adjusting = false
    /// 地図を保存したあとに置いた・動かした（保存し直してもらう）
    @State private var movedSinceMap = false

    var body: some View {
        // カメラとパネルを重ねずに上下に分ける。置くのはスマホそのものの位置なので、真ん中の照準は出さない
        VStack(spacing: 0) {
            ZStack {
                if ar.isSupported {
                    ARContainerView(controller: ar)
                } else if isDemoPlace {
                    #if DEBUG
                    DemoRoomView(shot: .place) {
                        MovieDemoState.shared.placed = true
                        message = "置けた！"
                    }
                    #endif
                } else {
                    Color(.secondarySystemBackground)
                    Text("AR は実機で動きます。\nここでは置き場所の名前と置き方だけ決められます。")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
                VStack(spacing: 6) {
                    if let message { BannerView(text: message) }
                    if let surfaceText, message == nil { SurfaceChip(text: surfaceText.text, warn: surfaceText.warn) }
                    Spacer(minLength: 0)
                    if let hint, message == nil { CameraHint(phase: hint).id(hint) }
                    // 置くのは、今のスマホの位置（目印は画面の下に）
                    if showsHandSpot || (isDemoPlace && message == nil) { HandSpotMark() }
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
        .onChange(of: model.course.places) {
            ar.setCourse(model.course)
            ar.showMarkers(selected: selected)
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
            ProgressView(value: mapProgress).tint(ar.canSaveMap ? PlayStyle.green : PlayStyle.gold).accessibilityLabel("映した量")
            mapButton
        }
    }

    private var mapButton: some View {
        Button(saving ? "保存中…" : "地図を保存") { saveMap() }
            .buttonStyle(PrimaryButtonStyle(color: PlayStyle.gold, textColor: .black))
            .disabled(saving || !ar.canSaveMap)
    }

    /// 面に置くとき、どの面に置かれるかを上に出す。机の上のつもりが床に置かれるのを防ぐ
    private var surfaceText: (text: String, warn: Bool)? {
        guard ar.isSupported, mode == .surface, !mapOnly, ar.tracking == .normal else { return nil }
        guard !selectedIsPlaced || adjusting else { return nil }
        switch ar.aimSurface {
        case .table: return ("机・台の面に置きます（金色の面）", false)
        case .floor: return ("床に置きます（青い面）", false)
        case .wall: return ("壁に置きます", false)
        case .estimated: return ("まだ面が見つかっていません。机の上を、斜め上からゆっくり映してね（見つかると金色になります）", true)
        case nil: return ("面を探しています…", true)
        }
    }

    /// 開発用：ムービーの撮影で、3D の部屋に置く見本
    private var isDemoPlace: Bool {
        #if DEBUG
        MovieDemo.scene == "place"
        #else
        false
        #endif
    }

    /// 「このスマホの位置に置きます」を出すか（置く前と、置き直すとき）
    private var showsHandSpot: Bool {
        ar.isSupported && !mapOnly && selected != nil && (!selectedIsPlaced || adjusting) && ar.tracking == .normal
    }

    /// カメラの上に出す動く絵。やることがなければ出さない
    private var hint: CameraHint.Phase? {
        guard ar.isSupported, !saving else { return nil }
        if ar.tracking != .normal { return .sweep }
        if !mapOnly, !selectedIsPlaced { return selected == nil ? nil : ar.canPlaceNow ? .press : .aim }
        // ここからは地図の保存
        guard mapOnly ? !store.hasWorldMap(model.course.id) : needsMap else { return nil }
        return ar.canSaveMap ? .press : .sweep
    }

    /// 地図がどのくらいできたか（ARKit の 4 段階）
    private var mapProgress: Double {
        switch ar.mappingStatus {
        case .mapped: 1
        case .extending: 0.7
        case .limited: 0.35
        default: 0.05
        }
    }

    /// 全部置いて、あとは地図を保存するだけ
    private var needsMap: Bool {
        !locked && selectedIsPlaced && nextUnplaced == nil && (movedSinceMap || !store.hasWorldMap(model.course.id))
    }

    /// 上から：どこを置くか（手順の画面では決まっている） → 押すボタン 1 つ → 細かい調整（開いたときだけ）
    private var placePanel: some View {
        VStack(spacing: 10) {
            if !locked {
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
                    HStack {
                        Label(selected.flatMap { model.course.place($0) }.map(menuLabel) ?? "置き場所を選ぶ", systemImage: "mappin")
                        Spacer()
                        Text("\(ar.placedIDs.count)/\(model.course.places.count)").foregroundStyle(.secondary)
                        Image(systemName: "chevron.up.chevron.down").font(.caption)
                    }
                    .font(.headline)
                    .frame(minHeight: PlayStyle.minTap)
                }
            }
            if !selectedIsPlaced {
                Text("スマホを、謎を置きたい所まで持っていって押してね（机の上なら、スマホを机に置くくらいの所）")
                    .font(PlayStyle.small).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("ここに置く") { place() }
                    .buttonStyle(PrimaryButtonStyle(color: PlayStyle.gold, textColor: .black))
                    .tutorialSpot(.place)
                    .disabled(selected == nil || (ar.isSupported && !ar.canPlaceNow))
            } else if !locked, let next = nextUnplaced {
                Button("次：\(next.label)") { selected = next.id }.buttonStyle(PrimaryButtonStyle())
            } else if needsMap {
                ProgressView(value: mapProgress).tint(ar.canSaveMap ? PlayStyle.green : PlayStyle.gold).accessibilityLabel("映した量")
                mapButton.tutorialSpot(.mapSave)
            }
            if selectedIsPlaced {
                Button { withAnimation { adjusting.toggle() } } label: {
                    Label("位置を直す", systemImage: adjusting ? "chevron.down" : "chevron.right")
                        .font(.subheadline)
                }
                .buttonStyle(TextButtonStyle())
                if adjusting { adjustPanel }
            }
        }
    }

    private var adjustPanel: some View {
        VStack(spacing: 8) {
            if selectedIsPlaced {
                HStack(spacing: 6) {
                    nudge("↑", "上") { ar.nudge(id: $0, up: 0.01) }
                    nudge("↓", "下") { ar.nudge(id: $0, up: -0.01) }
                    nudge("前", "前") { ar.nudge(id: $0, forward: 0.01) }
                    nudge("後", "後ろ") { ar.nudge(id: $0, forward: -0.01) }
                    nudge("←", "左") { ar.nudge(id: $0, right: -0.01) }
                    nudge("→", "右") { ar.nudge(id: $0, right: 0.01) }
                }
                Button("ここに置き直す") { place() }.buttonStyle(.bordered)
                    .disabled(ar.isSupported && !ar.canPlaceNow)
                if !locked, !needsMap {
                    Button("部屋の地図を保存し直す") { saveMap() }.buttonStyle(.bordered).disabled(saving || !ar.isSupported)
                }
            }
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

    private func updatePreview() {
        ar.placementPreview = (mode, 0)
    }

    private func nudge(_ icon: String, _ label: String, _ action: @escaping (String) -> [Double]?) -> some View {
        Button {
            guard let id = selected, let t = action(id) else { return }
            movedSinceMap = true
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
            flash("置き方を「手元」にしました")
            return
        }
        guard let t = ar.placeAnchor(id: id, mode: mode) else {
            flash("置けませんでした")
            return
        }
        model.update { c in
            if let i = c.places.firstIndex(where: { $0.id == id }) {
                c.places[i].transform = t
                c.places[i].mode = mode
            }
        }
        movedSinceMap = true
        flash("✓「\(model.course.place(id)?.label ?? id)」を置きました")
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
                movedSinceMap = false
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                if let onMapSaved { onMapSaved() } else { flash("✓ 部屋の地図を保存しました") }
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


/// カメラの上の、どの面に置かれるかの札
private struct SurfaceChip: View {
    var text: String
    var warn: Bool
    var body: some View {
        Label(text, systemImage: warn ? "exclamationmark.triangle.fill" : "square.dashed.inset.filled")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(warn ? .black : .white)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(warn ? PlayStyle.gold : .black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            .allowsHitTesting(false)
    }
}
