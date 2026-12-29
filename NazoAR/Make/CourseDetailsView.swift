import NazoCore
import SwiftUI

/// くわしい設定：たまにしか直さないもの（置き場所の名前・アイテム・旗と数の記憶）
struct CourseDetailsView: View {
    @Environment(ARController.self) private var ar
    var model: EditorModel
    @State private var newFlag = ""
    @State private var newCounter = ""

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                ForEach($model.course.places, id: \.id) { $p in
                    HStack {
                        TextField("名前", text: $p.label)
                        Text(modeLabel(p.mode)).font(.footnote).foregroundStyle(.secondary)
                        if CreationGuide.isPlaced(p.id, course: model.course, ar: ar) {
                            Image(systemName: "mappin.circle.fill").foregroundStyle(PlayStyle.green).accessibilityLabel("置いた")
                        }
                    }
                }
                .onDelete { idx in model.update { $0.places.remove(atOffsets: idx) } }
                if model.course.places.isEmpty { Text("まだないよ").foregroundStyle(.secondary) }
            } header: {
                Text("置き場所の名前")
            } footer: {
                Text("名前をタップすると直せます。左にスワイプで消す。")
            }

            Section {
                ForEach($model.course.items, id: \.id) { $item in
                    if Reveal.isTemplateItem(item.id) {
                        Text("\(item.icon) \(item.name)（自動）").foregroundStyle(.secondary).deleteDisabled(true)
                    } else { HStack {
                        TextField("絵", text: $item.icon).frame(width: 44)
                        TextField("名前", text: $item.name)
                        Picker("形", selection: Binding(get: { item.model ?? "" }, set: { item.model = $0.isEmpty ? nil : $0 })) {
                            Text("なし").tag("")
                            ForEach(PartCatalog.models, id: \.value) { Text($0.label).tag($0.value) }
                        }
                        .labelsHidden()
                    } }
                }
                .onDelete { idx in model.update { $0.items.remove(atOffsets: idx) } }
                Button { model.addItem() } label: { Label("アイテムを足す", systemImage: "plus.circle.fill") }
            } header: {
                Text("アイテム")
            } footer: {
                Text("遊ぶ人が手に入れて、持ち物に入れるもの。")
            }

            Section {
                let flags = model.course.flags.filter { !Reveal.isTemplateFlag($0) }
                ForEach(flags, id: \.self) { Text("🚩 \($0)") }
                    .onDelete { idx in model.update { c in c.flags.removeAll { f in idx.contains { flags[$0] == f } } } }
                HStack {
                    TextField("新しい旗の名前（例 f_door）", text: $newFlag)
                    Button("足す") { model.addFlag(newFlag); newFlag = "" }.disabled(isBlank(newFlag))
                }
            } header: {
                Text("旗")
            } footer: {
                Text("「ドアが開いた」のように、起きたかどうかを仕掛けが覚えておくもの。")
            }

            Section {
                ForEach(model.course.counters, id: \.self) { Text("🔢 \($0)") }
                    .onDelete { idx in model.update { $0.counters.remove(atOffsets: idx) } }
                HStack {
                    TextField("新しい数の名前（例 c_knock）", text: $newCounter)
                    Button("足す") { model.addCounter(newCounter); newCounter = "" }.disabled(isBlank(newCounter))
                }
            } header: {
                Text("数")
            } footer: {
                Text("「3 回たたいた」のように、回数を仕掛けが覚えておくもの。")
            }

            Section {
                let cam = model.course.camera ?? CameraSettings()
                Toggle("フィルムの枚数を決める", isOn: Binding(
                    get: { cam.film != nil },
                    set: { on in model.update { c in var s = c.camera ?? CameraSettings(); s.film = on ? 20 : nil; c.camera = s } }))
                if let film = cam.film {
                    Stepper("フィルム：\(film) 枚", value: Binding(
                        get: { film }, set: { v in model.update { c in var s = c.camera ?? CameraSettings(); s.film = v; c.camera = s } }), in: 1...99)
                }
                Toggle("内カメで撮れる", isOn: Binding(
                    get: { cam.front ?? true },
                    set: { on in model.update { c in var s = c.camera ?? CameraSettings(); s.front = on; c.camera = s } }))
                Stepper("写る距離：\(String(format: "%.1f", cam.photoDistance ?? PhotoMath.maxDistance))m", value: Binding(
                    get: { cam.photoDistance ?? PhotoMath.maxDistance },
                    set: { v in model.update { c in var s = c.camera ?? CameraSettings(); s.photoDistance = v; c.camera = s } }),
                        in: 0.5...10, step: 0.5)
            } header: {
                Text("カメラ")
            } footer: {
                Text("フィルムを決めないと無制限（写真は 30 枚まで残せる）。写真を消してもフィルムは戻りません。")
            }
        }
        .navigationTitle("くわしい設定")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func isBlank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespaces).isEmpty }

    private func modeLabel(_ m: PlaceMode) -> String {
        switch m {
        case .surface: "面"
        case .forward: "前方"
        case .hand: "手元"
        }
    }
}
