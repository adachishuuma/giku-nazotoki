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
                    HowToCard(onMake: makeNew, onPlayTutorial: playTutorial, onMakeTutorial: makeTutorial)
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
                    CourseMakeView(model: editor)
                }
            }
            .navigationDestination(for: EditRoute.self) { route in
                if let editor {
                    EditDestination(model: editor, route: route)
                        // 「次の謎へ」は、今の画面と入れ替える（戻るで前の謎に戻らないように）
                        .environment(\.replaceRoute) { next in
                            if !path.isEmpty { path.removeLast() }
                            path.append(next)
                        }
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

    /// 遊び方の練習：仮想の部屋で、練習のコースを遊ぶ（コースの一覧には入れない）
    private func playTutorial() {
        playing = PlayViewModel(course: .playTutorial(), store: store, ar: ar)
    }

    /// 作り方の練習：新しいコースを、スポットライトの案内つきで作る
    private func makeTutorial() {
        let c = CourseStore.newCourse()
        try? store.save(c)
        editor = EditorModel(course: c)
        editor?.tutorial = true
        path.append(c.id)
    }

    private func makeNew() {
        let c = CourseStore.newCourse()
        try? store.save(c)
        openEditor(c)
    }

    private func openEditor(_ c: Course) {
        editor = EditorModel(course: c)
        #if DEBUG
        // 開発用：-NazoTutorialOn で、どのページでも作り方の練習の案内を出す（画面の確認用）
        if ProcessInfo.processInfo.arguments.contains("-NazoTutorialOn") { editor?.tutorial = true }
        #endif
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
        // -NazoMovie <場面>：作り方ムービーを撮るための見本のコースで、作る手順の画面を開く
        if MovieDemo.playScene != nil, playing == nil {
            let c = MovieDemo.course(MovieDemo.playScene ?? "")
            try? store.save(c)
            let vm = PlayViewModel(course: c, store: store, ar: ar)
            playing = vm
            vm.begin(resume: false)
            Task { @MainActor in await MovieDemo.runPlay(vm) }
            return
        }
        if let scene = MovieDemo.scene, path.isEmpty {
            let c = MovieDemo.course(scene)
            try? store.save(c)
            openEditor(c)
        }
        // -NazoMakeTutorial / -NazoPlayTutorial：作り方・遊び方の練習を開く
        if ProcessInfo.processInfo.arguments.contains("-NazoMakeTutorial"), path.isEmpty {
            makeTutorial()
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-NazoPlayTutorial"), playing == nil {
            playTutorial()
            playing?.begin(resume: false)
            // -NazoTutorialAuto：練習を自動で進める（案内の文が順に変わるかの確認用）
            if ProcessInfo.processInfo.arguments.contains("-NazoTutorialAuto"), let vm = playing {
                Task { @MainActor in await Self.autoTutorial(vm) }
            }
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

    /// 開発用：練習を自動で進める。各段階で 3 秒ずつ止まる（その間に画面を撮る）
    private static func autoTutorial(_ vm: PlayViewModel) async {
        func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        let words = ["つくえ", "さかな", "かげ"]
        await wait(4)                                   // 0: 見回そう
        vm.tapped("p_1"); await wait(3)                 // 1: 答えを入れよう
        vm.answer("q_1", text: words[0]); await wait(3) // 2: 正解！
        vm.closeCorrect(); vm.sheet = nil; await wait(3) // 3: あと 2 問
        for i in 1...2 { vm.answer("q_\(i + 1)", text: words[i]); vm.closeCorrect(); await wait(0.3) }
        vm.sheet = nil; await wait(3)                   // 4: 問題用紙を開こう
        vm.open(.question("t_1")); await wait(3)        // 5: マスに書こう
        vm.sheet = nil; await wait(3)                   // 6: 空中ペンを持とう
        vm.heldItem = ToolKind.airPen.itemID; await wait(3) // 7: なぞって結ぼう
        let pts = ["p_1", "p_2", "p_3"].compactMap { vm.ar.screenPoint(of: $0) }
        if let first = pts.first {
            vm.penBegan(at: first)
            for p in pts.dropFirst() {
                for k in 1...12 {
                    let prev = pts[pts.firstIndex(of: p)! - 1]
                    let t = CGFloat(k) / 12
                    vm.penMoved(to: CGPoint(x: prev.x + (p.x - prev.x) * t, y: prev.y + (p.y - prev.y) * t))
                    await wait(0.03)
                }
            }
            vm.penEnded()
        }
        await wait(3)                                   // 8: 形を答えよう
        vm.heldItem = nil
        vm.open(.question("t_1")); await wait(3)        // 9: アルファベットを入れて
        vm.answer("t_1", text: "V"); await wait(1)
        vm.closeCorrect(); vm.sheet = nil; await wait(3) // 10: 大謎の光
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
