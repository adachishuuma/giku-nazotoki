import ARKit
import NazoCore
import SwiftUI

/// 仕掛けカードの「撮った」の絞り込みを選ぶ画面（screens.md「作る画面：M8」）。
/// 何が写っている・どこから・どのカメラ・顔・見ていないとき・何枚目 を 1 画面で選び、1 行の文にして見せる。
struct PhotoFilterEditor: View {
    @Binding var value: [String: JSONValue]
    var course: Course
    var title: String

    var body: some View {
        Form {
            Section {
                Text(Self.summary(value, course: course)).font(.system(size: 16, weight: .bold))
            } footer: {
                Text("書いた所を全部満たす写真のときだけ動きます。空ならどの写真でも。")
            }
            Section("何が写っている") {
                let shows = value["shows"]?.strings ?? []
                ForEach(Array(shows.enumerated()), id: \.offset) { i, id in
                    HStack {
                        Text(label(id))
                        Spacer()
                        Button {
                            var s = shows
                            s.remove(at: i)
                            set("shows", s.isEmpty ? nil : .array(s.map(JSONValue.string)))
                        } label: { Image(systemName: "minus.circle.fill").foregroundStyle(PlayStyle.red) }
                        .buttonStyle(.borderless)
                    }
                }
                Menu("＋ 写っている物を足す") {
                    ForEach(showOptions.filter { !shows.contains($0.0) }, id: \.0) { o in
                        Button(o.1) { set("shows", .array((shows + [o.0]).map(JSONValue.string))) }
                    }
                }
            }
            Section("どこから") {
                picker("この視点から（そろう絵）", "from", course.places.filter { $0.align != nil }.map { ($0.id, $0.label) })
                picker("この場所の近くから", "near", course.places.filter { $0.align == nil }.map { ($0.id, $0.label) })
                if value["near"] != nil {
                    Stepper("近くの距離：\(String(format: "%.1f", value["nearDistance"]?.number ?? PhotoFilter.defaultNearDistance))m",
                            value: Binding(get: { value["nearDistance"]?.number ?? PhotoFilter.defaultNearDistance },
                                           set: { set("nearDistance", .number($0)) }),
                            in: 0.3...5, step: 0.1)
                }
            }
            Section("どのカメラ") {
                Picker("カメラ", selection: Binding(get: { value["camera"]?.string ?? "" },
                                                 set: { set("camera", $0.isEmpty ? nil : .string($0)) })) {
                    Text("どちらでも").tag("")
                    Text("外カメ").tag(CameraSide.back.rawValue)
                    Text("内カメ").tag(CameraSide.front.rawValue)
                }
                .pickerStyle(.segmented)
                toggle("顔が写っている（内カメ）", "face")
            }
            Section {
                toggle("画面を見ていないときに撮った", "notWatching")
                if !ARFaceTrackingConfiguration.isSupported || !ARWorldTrackingConfiguration.supportsUserFaceTracking {
                    Text("この機種では動きません（顔の向きが取れません）").font(PlayStyle.small).foregroundStyle(PlayStyle.redText)
                }
            } header: {
                Text("見ていないとき")
            }
            Section("そのほか") {
                Toggle("何枚目か", isOn: Binding(get: { value["index"] != nil }, set: { set("index", $0 ? .number(1) : nil) }))
                if let n = value["index"]?.number {
                    Stepper("\(Int(n)) 枚目", value: Binding(get: { Int(n) }, set: { set("index", .number(Double($0))) }), in: 1...99)
                }
                TextField("この意味が付いている（例：答えの印）", text: Binding(
                    get: { value["tag"]?.string ?? "" }, set: { set("tag", $0.isEmpty ? nil : .string($0)) }))
                if let presets = course.presetPhotos, !presets.isEmpty {
                    picker("あらかじめ撮った写真", "preset", presets.map { ($0.id, $0.label) })
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var showOptions: [(String, String)] {
        course.allThings.map { ($0.id, "👻 \($0.label)") }
            + course.places.filter { $0.align == nil }.map { ($0.id, "📍 \($0.label)") }
            + course.items.filter { $0.id != cameraItemID }.map { ($0.id, "\($0.icon) \($0.name)") }
    }

    private func label(_ id: String) -> String {
        course.thing(id).map { "👻 \($0.label)" } ?? course.place(id).map { "📍 \($0.label)" }
            ?? course.item(id).map { "\($0.icon) \($0.name)" } ?? id
    }

    private func set(_ key: String, _ v: JSONValue?) {
        var o = value
        o[key] = v
        value = o
    }

    private func picker(_ label: String, _ key: String, _ options: [(String, String)]) -> some View {
        Picker(label, selection: Binding(get: { value[key]?.string ?? "" }, set: { set(key, $0.isEmpty ? nil : .string($0)) })) {
            Text("（なし）").tag("")
            ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
        }
    }

    private func toggle(_ label: String, _ key: String) -> some View {
        Toggle(label, isOn: Binding(get: { value[key]?.bool ?? false }, set: { set(key, $0 ? .bool(true) : nil) }))
    }

    /// 絞り込みの JSON（文字の配列でも）をオブジェクトにする
    static func object(from v: JSONValue) -> [String: JSONValue]? {
        if let o = v.object { return o }
        if let a = v.array { return ["shows": .array(a)] }
        return nil
    }

    /// 1 行の文（例「猫が写っている・内カメ」）
    static func summary(_ o: [String: JSONValue], course: Course) -> String {
        guard let f = try? JSONValue.build(PhotoFilter.self, from: o) else { return "どの写真でも" }
        return f.summary(course: course)
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
