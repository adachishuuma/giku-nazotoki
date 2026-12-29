import NazoCore
import SwiftUI

/// 仕掛けを、部屋に物を置いて実際に試す（AR）。
/// 1. 仕掛けが使う場所を目の前に置く 2. その仕掛けだけを入れた試しのコースで遊ぶ画面を開く。
/// 試しのコースは保存しない（遊んだ記録・写真は閉じるときに消す）。
struct GimmickTryView: View {
    @Environment(CourseStore.self) private var store
    @Environment(ARController.self) private var ar
    /// 試しのコース（置いた位置をここに入れていく）
    @State private var course: Course
    /// 置く場所（仕掛けと、その仕掛けが使う物の場所）
    let needed: [String]
    let sourceID: String
    var onClose: () -> Void
    @State private var selected: String?
    @State private var placed: Set<String> = []
    @State private var playing: PlayViewModel?
    @State private var message: String?

    static let testID = "_gimmick-test"

    init(gimmick: Gimmick, in source: Course, onClose: @escaping () -> Void) {
        let (c, needed) = Self.makeCourse(gimmick: gimmick, source: source)
        _course = State(initialValue: c)
        self.needed = needed
        self.sourceID = source.id
        self.onClose = onClose
        _selected = State(initialValue: needed.first)
    }

    var body: some View {
        ZStack {
            if let vm = playing {
                PlayRootView(vm: vm, onExit: close)
            } else {
                placingView
            }
        }
    }

    private var placingView: some View {
        ZStack(alignment: .bottom) {
            ARContainerView(controller: ar).ignoresSafeArea()
            VStack(spacing: 10) {
                HStack {
                    Button("やめる", action: close).buttonStyle(.bordered)
                    Spacer()
                }
                Spacer()
                if let message {
                    Text(message).font(.subheadline.bold()).padding(8).background(.black.opacity(0.6), in: Capsule()).foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text(needed.isEmpty ? "この仕掛けは、置く場所がありません" : "使う場所を、目の前に置こう")
                        .font(.headline)
                    if !needed.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(needed, id: \.self) { id in
                                    Button {
                                        selected = id
                                    } label: {
                                        Label(course.place(id)?.label ?? id, systemImage: placed.contains(id) ? "checkmark.circle.fill" : "circle")
                                            .padding(.horizontal, 10).padding(.vertical, 6)
                                            .background(selected == id ? PlayStyle.blue.opacity(0.25) : Color(.secondarySystemBackground), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        Text("置きたい所にスマホを向けて「ここに置く」。物は約 80cm 先に出ます。")
                            .font(.caption).foregroundStyle(.secondary)
                        Button { place() } label: {
                            Label("ここに置く", systemImage: "mappin.and.ellipse").frame(maxWidth: .infinity, minHeight: PlayStyle.minTap)
                        }
                        .buttonStyle(.bordered)
                        .disabled(selected == nil)
                    }
                    Button { start() } label: {
                        Label("試す", systemImage: "play.fill").frame(maxWidth: .infinity, minHeight: PlayStyle.minTap)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!needed.isEmpty && placed.isEmpty)
                }
                .padding(14)
                .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 18))
            }
            .padding(12)
        }
        .onAppear {
            ar.mode = .make
            ar.eventsEnabled = false
            ar.onTapPlace = { id in if needed.contains(id) { selected = id } }
            ar.start(course: course, worldMap: nil)
            ar.setCourse(course)
            ar.showMarkers(selected: selected)
            ar.placementPreview = (.forward, 0.8)
        }
        .onChange(of: selected) { ar.showMarkers(selected: selected) }
    }

    private func place() {
        guard let id = selected else { return }
        guard let t = ar.placeAnchor(id: id, mode: .forward, forwardMeters: 0.8) else {
            flash("置けませんでした。ゆっくり動かしてね")
            return
        }
        if let i = course.places.firstIndex(where: { $0.id == id }) {
            course.places[i].transform = t
            course.places[i].mode = .forward
        }
        placed.insert(id)
        ar.setCourse(course)
        // 次のまだ置いていない場所へ
        selected = needed.first { !placed.contains($0) } ?? id
        ar.showMarkers(selected: selected)
    }

    private func start() {
        ar.placementPreview = nil
        ar.onTapPlace = nil
        ar.mode = .play
        store.deleteSave(Self.testID)
        store.deletePhotos(Self.testID)
        let vm = PlayViewModel(course: course, store: store, ar: ar, imageCourseID: sourceID)
        playing = vm
    }

    private func close() {
        playing?.stop()
        playing = nil
        ar.placementPreview = nil
        ar.onTapPlace = nil
        ar.mode = .play
        store.delete(Self.testID)
        onClose()
    }

    private func flash(_ text: String) {
        message = text
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            if message == text { message = nil }
        }
    }

    /// その仕掛けだけを入れた試しのコースを作る。置く場所は、仕掛けとその仕掛けが使う物の場所
    static func makeCourse(gimmick: Gimmick, source: Course) -> (Course, [String]) {
        var c = source
        c.id = testID
        c.title = "試す：\(gimmick.title)"
        c.story = "仕掛け「\(gimmick.title)」を試します。"
        c.timeLimitSec = nil
        // 謎カードは手元に出す（置き場所の位置は試しでは決めていないため）
        for ti in c.turns.indices {
            for qi in c.turns[ti].questions.indices { c.turns[ti].questions[qi].place = nil }
        }
        c.finale.place = nil
        // 仕掛けが使う物・場所
        let placeIDs = Set(source.places.map(\.id)), thingIDs = Set(source.allThings.map(\.id))
        var usedPlaces: [String] = [], usedThings: [String] = []
        EditorModel.walkStrings(gimmick) { s in
            if placeIDs.contains(s), !usedPlaces.contains(s) { usedPlaces.append(s) }
            if thingIDs.contains(s), !usedThings.contains(s) { usedThings.append(s) }
            return s
        }
        for tid in usedThings {
            guard let t = source.thing(tid) else { continue }
            EditorModel.walkStrings(t) { s in
                if placeIDs.contains(s), !usedPlaces.contains(s) { usedPlaces.append(s) }
                return s
            }
        }
        // 物は、仕掛けが使う物だけ出す（ほかの物が目の前に出てこないように）
        c.things = source.allThings.filter { usedThings.contains($0.id) }
        // 物がいる場所も置く
        for t in c.allThings where !usedPlaces.contains(t.place) { usedPlaces.append(t.place) }
        // 置き場所はすべて、まだ置いていない状態から（★仮：元のコースで置いた位置は使わない）
        for i in c.places.indices { c.places[i].transform = Place.identity }
        // 仕掛けはこれだけ（カメラは、どのコースでもはじめから持っている）
        c.gimmicks = [gimmick]
        return (c, usedPlaces)
    }
}
