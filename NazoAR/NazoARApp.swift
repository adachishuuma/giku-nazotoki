import NazoCore
import SwiftUI

@main
struct NazoARApp: App {
    @State private var store = CourseStore()
    /// AR は 1 つだけ。作る画面から遊ぶ画面へ、アプリを閉じずに渡せるように使い回す
    @State private var ar = ARController()

    var body: some Scene {
        WindowGroup {
            CourseListView()
                .environment(store)
                .environment(ar)
                .onAppear { KeyboardDismisser.install() }
        }
    }
}

/// コース一覧
struct CourseListView: View {
    @Environment(CourseStore.self) private var store
    @Environment(ARController.self) private var ar
    @State private var playing: PlayViewModel?
    /// 作る画面の中の行き先（EditRoute）も積めるよう、型を問わない並びにする
    @State private var path = NavigationPath()
    @State private var blocked: ValidationReport?
    /// 遊べなかったコース（知らせの窓から、そのまま直す画面へ行くため）
    @State private var blockedCourse: Course?
    @State private var deleting: Course?
    @State private var deleteFailed: String?
    /// 作っているコース。行き先（navigationDestination）は一番外側にまとめて置き、ここから中身を渡す
    @State private var editor: EditorModel?
    /// コース ID → 遊べるか（検証を通るか）
    @State private var playable: [String: Bool] = [:]

    var body: some View {
        // ここで一度読んでおかないと、editor が変わっても行き先の画面が作り直されず、作る画面が真っ白になる
        let editor = editor
        NavigationStack(path: $path) {
            // 左スワイプで消せるように List にする（見た目はカードのまま）
            List {
                Group {
                    HowToCard(onMake: makeNew, onLibrary: openLibrary)
                    let ready = store.courses.filter { playable[$0.id] ?? false }
                    let making = store.courses.filter { !(playable[$0.id] ?? false) }
                    if !ready.isEmpty {
                        sectionTitle("遊べるコース", icon: "play.circle.fill", color: PlayStyle.blue)
                        ForEach(ready, id: \.id) { c in card(c, ready: true).swipeToDelete { deleting = c } }
                    }
                    if !making.isEmpty {
                        sectionTitle("作りかけのコース", icon: "hammer.fill", color: PlayStyle.goldText)
                        ForEach(making, id: \.id) { c in card(c, ready: false).swipeToDelete { deleting = c } }
                    }
                }
                .listRowInsets(EdgeInsets(top: 9, leading: 16, bottom: 9, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color(.systemGroupedBackground))
            .onChange(of: store.courses, initial: true) {
                // 遊べるかどうかは重いので、コースが変わったときだけ調べる
                playable = Dictionary(uniqueKeysWithValues: store.courses.map { ($0.id, Validator.validate($0).isPlayable) })
            }
            .navigationTitle("NazoAR")
            .navigationDestination(for: String.self) { id in
                if let editor, editor.course.id == id {
                    if id == CourseStore.libraryID {
                        GimmickLibraryView(model: editor)
                    } else {
                        CourseMakeView(model: editor)
                    }
                }
            }
            .navigationDestination(for: EditRoute.self) { route in
                if let editor {
                    EditDestination(model: editor, route: route)
                }
            }
            .fullScreenCover(item: $playing) { vm in
                PlayRootView(vm: vm, onExit: { playing = nil })
            }
            .alert("このコースはまだ遊べません", isPresented: Binding(get: { blocked != nil }, set: { if !$0 { blocked = nil } })) {
                Button("直す") { if let c = blockedCourse { openEditor(c) } }
                Button("やめる", role: .cancel) {}
            } message: {
                Text((blocked?.errors.prefix(3).map(\.message) ?? []).joined(separator: "\n"))
            }
            .onAppear(perform: debugAutoPlay)
            // 消すコースは、窓に渡して持たせる。「消す」を押したときに deleting が先に空になって、消えないことがあったため
            .confirmationDialog("「\(deleting?.title ?? "")」を消しますか？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { course in
                Button("消す", role: .destructive) { delete(course) }
                Button("やめる", role: .cancel) {}
            } message: { _ in
                Text("置いた位置・部屋の地図・遊んだとちゅうの記録も消えます。元には戻せません。")
            }
            .alert("消せませんでした", isPresented: Binding(get: { deleteFailed != nil }, set: { if !$0 { deleteFailed = nil } })) {
                Button("OK") {}
            } message: {
                Text(deleteFailed ?? "")
            }
        }
    }

    private func sectionTitle(_ text: String, icon: String, color: Color) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(color)
            .padding(.top, 4)
    }

    private func card(_ c: Course, ready: Bool) -> some View {
        CourseCard(
            course: c,
            ready: ready,
            isSample: c.id == "sample-study",
            hasSave: store.hasSave(c.id),
            hasMap: store.hasWorldMap(c.id),
            onPlay: { play(c) },
            onEdit: { openEditor(c) },
            onDelete: {
                // メニューが閉じきる前に窓を出すと、出ないことがあるので、少し待つ
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(250))
                    deleting = c
                }
            }
        )
    }

    private func delete(_ c: Course) {
        // 作る画面の中身が残っていると、あとで閉じたときに保存されて戻ってくるので、先に手放す
        if editor?.course.id == c.id {
            editor?.dirty = false
            editor = nil
        }
        if let error = store.delete(c.id) { deleteFailed = error }
        deleting = nil
    }

    private func makeNew() {
        let c = CourseStore.newCourse()
        try? store.save(c)
        openEditor(c)
    }

    /// 仕掛けをつくる（コースとは別に作っておく）
    private func openLibrary() {
        editor = EditorModel(course: store.library())
        path.append(CourseStore.libraryID)
    }

    private func openEditor(_ c: Course) {
        editor = EditorModel(course: c)
        path.append(c.id)
    }

    /// 開発用：起動の引数 -NazoDemoPlay で、最初のコースを試しモードですぐ遊ぶ（画面の確認用）
    private func debugAutoPlay() {
        #if DEBUG
        // -NazoKeepOnlySamples：見本（ID が sample- で始まる）のほかのコースを全部消す（開発用）
        if ProcessInfo.processInfo.arguments.contains("-NazoKeepOnlySamples") {
            for c in store.courses where !c.id.hasPrefix("sample-") { store.delete(c.id) }
        }
        if ProcessInfo.processInfo.arguments.contains("-NazoDemoEdit"), let c = store.courses.first, path.isEmpty {
            openEditor(c)
        }
        // -NazoDemoGimmick：新しいコースの仕掛けの小問から、仕掛けの画面を開く
        if ProcessInfo.processInfo.arguments.contains("-NazoDemoGimmick"), path.isEmpty {
            var c = CourseStore.newCourse()
            c.title = "仕掛けの確認"
            c.story = "確認"
            c.gimmicks = [Gimmick(id: "g_1", title: "新しい仕掛け", trigger: .start, actions: [.message(text: "何か起きた！")])]
            c.turns[0].questions[0].kind = .gimmick
            c.turns[0].questions[0].gimmick = "g_1"
            try? store.save(c)
            openEditor(c)
            path.append(EditRoute.gimmick("g_1"))
            return
        }
        // -NazoDemoNew：新しいコースを作って、作る手順の画面を開く
        if ProcessInfo.processInfo.arguments.contains("-NazoDemoNew"), path.isEmpty {
            let c = CourseStore.newCourse()
            try? store.save(c)
            openEditor(c)
        }
        guard ProcessInfo.processInfo.arguments.contains("-NazoDemoPlay"), playing == nil, let c = store.courses.first else { return }
        let vm = PlayViewModel(course: c, store: store, ar: ar)
        playing = vm
        vm.begin(resume: false)
        let steps = ProcessInfo.processInfo.arguments.drop { $0 != "-NazoDemoSteps" }.dropFirst().first ?? ""
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            for step in steps.split(separator: ",") {
                let parts = step.split(separator: ":").map(String.init)
                switch parts.first {
                case "answer": vm.answer(parts[1], text: parts[2])
                case "close": vm.closeCorrect()
                case "pinch": vm.trialPinch(parts[1])
                case "combine": _ = vm.combine(Array(parts.dropFirst()))
                case "hold": vm.heldItem = parts[1]
                case "use": vm.use(on: parts[1])
                case "open": vm.open(parts[1] == "memo" ? .memo : parts[1] == "inventory" ? .inventory : .question(parts[1]))
                default: break
                }
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
        #endif
    }

    /// 遊ぶ前に必ず検証を通す
    private func play(_ c: Course) {
        let report = Validator.validate(c)
        guard report.isPlayable else {
            blockedCourse = c
            blocked = report
            return
        }
        playing = PlayViewModel(course: c, store: store, ar: ar)
    }
}

extension PlayViewModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}
