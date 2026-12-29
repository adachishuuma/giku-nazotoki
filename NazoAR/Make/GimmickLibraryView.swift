import NazoCore
import SwiftUI

/// 仕掛けをつくる（コースとは別）。ここで作った仕掛けは、コースを作るときに「作っておいた仕掛けから選ぶ」で取り込める。
/// 中身は見えないコース（CourseStore.libraryID）で、仕掛け・物・置き場所・持ち物をいっしょに入れておく。
struct GimmickLibraryView: View {
    @Environment(CourseStore.self) private var store
    var model: EditorModel
    @State private var newPlaceName = ""
    @State private var deleting: Gimmick?

    var body: some View {
        let c = model.course
        List {
            Section {
                ForEach(c.gimmicks, id: \.id) { g in
                    NavigationLink(value: EditRoute.gimmick(g.id)) {
                        EditorRow(icon: "gearshape.fill", color: PlayStyle.gold, title: g.title,
                                  detail: PartCatalog.summary(JSONValue.from(g.trigger), family: .trigger, course: c))
                    }
                }
                .onDelete { idx in deleting = idx.first.map { c.gimmicks[$0] } }
                Button { model.addGimmick() } label: { Label("仕掛けをつくる", systemImage: "plus.circle.fill").font(.headline) }
            } header: {
                Text("作っておいた仕掛け")
            } footer: {
                Text("「もし・いつ・どうなる」を組み立てて「▶︎ 試す」で確かめよう。コースを作るとき、仕掛けの欄の「作っておいた仕掛けから選ぶ」で使えます。")
            }

            Section {
                ForEach(c.allThings, id: \.id) { t in
                    NavigationLink(value: EditRoute.thing(t.id)) {
                        EditorRow(icon: "cube.fill", color: .purple, title: t.label, detail: t.behavior.effectiveVisibility.label)
                    }
                }
                NavigationLink(value: EditRoute.thing(nil)) { Label("物をつくる", systemImage: "plus.circle") }
            } header: {
                Text("仕掛けで使う物")
            } footer: {
                Text("恥ずかしがり屋の文字・飛ぶ蝶など。仕掛けで「写り方を変える」「動かす」などに使えます。")
            }

            Section {
                ForEach(c.places, id: \.id) { p in
                    Text(p.label)
                }
                .onDelete { idx in
                    let ids = idx.map { c.places[$0].id }
                    model.update { $0.places.removeAll { ids.contains($0.id) } }
                }
                HStack {
                    TextField("例：本棚の上", text: $newPlaceName)
                    Button("足す") {
                        model.addPlace(label: newPlaceName)
                        newPlaceName = ""
                    }
                    .disabled(newPlaceName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("仕掛けで使う場所（名前だけ）")
            } footer: {
                Text("部屋のどこに置くかは、コースに取り込んでから決めます。")
            }

            Section {
                NavigationLink(value: EditRoute.details) {
                    EditorRow(icon: "slider.horizontal.3", color: .gray, title: "持ち物・旗と数の記憶", detail: "仕掛けで使うアイテムや記憶を足す")
                }
            }
        }
        .navigationTitle("仕掛けをつくる")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { if model.dirty { store.saveLibrary(model.course); model.dirty = false } }
        .onChange(of: model.course) { store.saveLibrary(model.course) }
        .confirmationDialog("「\(deleting?.title ?? "")」を消しますか？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { g in
            Button("消す", role: .destructive) { model.update { $0.gimmicks.removeAll { $0.id == g.id } } }
            Button("やめる", role: .cancel) {}
        }
    }
}

/// 作っておいた仕掛けから選んで、今のコースに取り込む。
/// question を渡すと（作る手順の「仕掛けを作る」から）、「この謎」をその謎にする
struct GimmickPickerSheet: View {
    @Environment(CourseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var model: EditorModel
    var question: String?
    var onImported: (String) -> Void = { _ in }
    @State private var library: Course?
    @State private var choosing: Gimmick?

    var body: some View {
        NavigationStack {
            Group {
                if let lib = library, !lib.gimmicks.isEmpty {
                    List(lib.gimmicks, id: \.id) { g in
                        Button {
                            if question == nil && EditorModel.usesQuestion(g.id, in: lib) {
                                choosing = g
                            } else {
                                take(g, question: question)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(g.title).font(.headline).foregroundStyle(.primary)
                                Text(PartCatalog.summary(JSONValue.from(g.trigger), family: .trigger, course: lib))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    ContentUnavailableView("作っておいた仕掛けがありません", systemImage: "gearshape",
                                           description: Text("最初の画面の「仕掛けをつくる」で作っておくと、ここから選べます。"))
                }
            }
            .navigationTitle("作っておいた仕掛け")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("やめる") { dismiss() } } }
            .confirmationDialog("どの謎の仕掛けにする？", isPresented: Binding(get: { choosing != nil }, set: { if !$0 { choosing = nil } }),
                                titleVisibility: .visible, presenting: choosing) { g in
                ForEach(model.course.allQuestions, id: \.id) { q in
                    Button(q.title.isEmpty ? q.id : q.title) { take(g, question: q.id) }
                }
                Button("やめる", role: .cancel) {}
            }
        }
        .onAppear { library = store.library() }
    }

    private func take(_ g: Gimmick, question: String?) {
        guard let lib = library else { return }
        let target = model.course.id
        if let id = model.importGimmick(g.id, from: lib, question: question, copyImage: { name in
            store.copyImage(name, from: CourseStore.libraryID, to: target)
        }) {
            onImported(id)
        }
        dismiss()
    }
}
