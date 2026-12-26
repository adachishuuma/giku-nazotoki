import NazoCore
import SwiftUI

/// 部品を選んでいる途中で、足りないもの（アイテム・旗・数）をその場で作る。
/// 作ったら、そのまま選ばれた状態で部品の画面に戻る。
struct QuickAdd: Identifiable {
    enum Kind { case item, flag, counter }

    let id = UUID()
    var kind: Kind
    /// 作ったものの ID（旗と数は名前）を受け取る
    var created: (String) -> Void
}

struct QuickAddView: View {
    var model: EditorModel
    var add: QuickAdd
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var icon = "📦"
    @State private var shape = ""

    private static let icons = ["🔑", "🗝️", "📦", "✉️", "📜", "💎", "🔦", "🧩", "📖", "🪙"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(placeholder, text: $name)
                } header: {
                    Text("名前")
                } footer: {
                    if isDuplicate {
                        Text("同じ名前がもうあります").foregroundStyle(PlayStyle.redText)
                    } else {
                        Text(help)
                    }
                }
                if add.kind == .item {
                    Section("絵") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 8) {
                            ForEach(Self.icons, id: \.self) { e in
                                Button { icon = e } label: {
                                    Text(e).font(.system(size: 28))
                                        .frame(maxWidth: .infinity, minHeight: PlayStyle.minTap)
                                        .background(icon == e ? PlayStyle.gold.opacity(0.3) : .clear, in: RoundedRectangle(cornerRadius: 8))
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        TextField("ほかの絵文字", text: $icon)
                    }
                    Section {
                        Picker("形", selection: $shape) {
                            Text("なし（絵のまま）").tag("")
                            ForEach(PartCatalog.models, id: \.value) { Text($0.label).tag($0.value) }
                        }
                    } footer: {
                        Text("部屋に出したときの見た目。")
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("やめる") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("作る", action: create).disabled(trimmed.isEmpty || isDuplicate)
                }
            }
        }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    private var isDuplicate: Bool {
        switch add.kind {
        case .item: model.course.items.contains { $0.name == trimmed }
        case .flag: model.course.flags.contains(trimmed)
        case .counter: model.course.counters.contains(trimmed)
        }
    }

    private var title: String {
        switch add.kind {
        case .item: "新しいアイテム"
        case .flag: "新しい旗"
        case .counter: "新しい数"
        }
    }

    private var placeholder: String {
        switch add.kind {
        case .item: "例：さびた鍵"
        case .flag: "例：ドアが開いた"
        case .counter: "例：たたいた回数"
        }
    }

    private var help: String {
        switch add.kind {
        case .item: "遊ぶ人が手に入れて、持ち物に入れるもの。"
        case .flag: "起きたかどうかを、仕掛けが覚えておくもの。"
        case .counter: "回数を、仕掛けが覚えておくもの。"
        }
    }

    private func create() {
        switch add.kind {
        case .item:
            let emoji = icon.trimmingCharacters(in: .whitespaces)
            add.created(model.addItem(name: trimmed, icon: emoji.isEmpty ? "📦" : emoji, shape: shape.isEmpty ? nil : shape))
        case .flag:
            model.addFlag(trimmed)
            add.created(trimmed)
        case .counter:
            model.addCounter(trimmed)
            add.created(trimmed)
        }
        dismiss()
    }
}
