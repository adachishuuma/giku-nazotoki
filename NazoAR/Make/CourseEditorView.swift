import NazoCore
import SwiftUI

/// 作る画面の入口。手順を終えるまでは手順の画面（CreationWizardView）、
/// 終えたら全体の作る画面（CourseEditorView）を出し、気になる所だけ直せるようにする。
struct CourseMakeView: View {
    @Environment(CourseStore.self) private var store
    var model: EditorModel

    var body: some View {
        Group {
            if store.isSetupDone(model.course.id) {
                CourseEditorView(model: model)
            } else {
                CreationWizardView(model: model)
            }
        }
        .onDisappear { if model.dirty { try? store.save(model.course) } }
    }
}

/// 作る画面の中の行き先（コース一覧の NavigationStack の一番外側で使う）
struct EditDestination: View {
    var model: EditorModel
    var route: EditRoute

    var body: some View {
        switch route {
        case .turn(let id): TurnEditView(model: model, turnID: id)
        case .question(let id): QuestionEditView(model: model, questionID: id)
        case .finale: FinaleEditView(model: model)
        case .gimmick(let id): GimmickEditView(model: model, gimmickID: id)
        case .placement(let id): PlacementView(model: model, focus: id)
        case .validation: ValidationView(model: model)
        case .courseInfo: CourseInfoView(model: model)
        }
    }
}

/// 作る画面 A：流れ図。ターンの箱を縦に並べる。追加・並べ替え・削除。
struct CourseEditorView: View {
    @Environment(CourseStore.self) private var store
    @Environment(ARController.self) private var ar
    var model: EditorModel
    @State private var saveReport: ValidationReport?
    /// 試しに遊ぼうとしたが、エラーで遊べない
    @State private var playBlocked: ValidationReport?
    @State private var playing: PlayViewModel?
    @State private var newFlag = ""
    @State private var newCounter = ""
    @State private var savedMessage: String?
    /// 検証は重い（詰みのチェックで状態を広げる）ので、コースが変わったときだけ行う
    @State private var report = ValidationReport(issues: [])

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Label("できあがり", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 15, weight: .bold)).foregroundStyle(PlayStyle.green)
                    Text("気になる所をタップして直せます。直したら「保存」を押してね。")
                        .font(PlayStyle.small).foregroundStyle(.secondary)
                }
                NavigationLink(value: EditRoute.courseInfo) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.course.title).bold()
                        Text(model.course.story.isEmpty ? "物語なし" : model.course.story)
                            .font(PlayStyle.small).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Button("▶︎ 試しに遊ぶ") { tryPlay() }.bold()
            } header: {
                Text("コース")
            }

            Section {
                ForEach(Array(model.course.turns.enumerated()), id: \.element.id) { i, t in
                    NavigationLink(value: EditRoute.turn(t.id)) {
                        TurnBox(index: i, turn: t)
                    }
                }
                .onMove { from, to in model.update { $0.turns.move(fromOffsets: from, toOffset: to) } }
                .onDelete { idx in model.update { $0.turns.remove(atOffsets: idx) } }
                Button("＋ ターンを足す") { model.addTurn() }
                NavigationLink(value: EditRoute.finale) {
                    VStack(alignment: .leading) {
                        Text("🏁 大謎").bold()
                        Text(model.course.finale.prompt.text).font(PlayStyle.small).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            } header: {
                Text("流れ図")
            } footer: {
                Text("並び順＝遊ぶ順。長押しで並べ替え、左にスワイプで消す。")
            }

            Section("仕掛けカード") {
                ForEach(model.course.gimmicks, id: \.id) { g in
                    NavigationLink(value: EditRoute.gimmick(g.id)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("⚙️ \(g.title)").bold()
                            Text(PartCatalog.summary(JSONValue.from(g.trigger), family: .trigger, course: model.course))
                                .font(PlayStyle.small).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { idx in model.update { $0.gimmicks.remove(atOffsets: idx) } }
                Button("＋ 仕掛けを足す") { model.addGimmick() }
            }

            Section("置き場所") {
                ForEach($model.course.places, id: \.id) { $p in
                    HStack {
                        TextField("名前", text: $p.label)
                        Text(modeLabel(p.mode)).font(PlayStyle.small).foregroundStyle(.secondary)
                        if ar.placedIDs.contains(p.id) || p.transform != Place.identity {
                            Image(systemName: "mappin.circle.fill").foregroundStyle(PlayStyle.green)
                        }
                    }
                }
                .onDelete { idx in model.update { $0.places.remove(atOffsets: idx) } }
                NavigationLink(value: EditRoute.placement(nil)) {
                    Label("部屋に置く（AR）", systemImage: "arkit")
                }
            }

            Section("アイテム") {
                ForEach($model.course.items, id: \.id) { $item in
                    HStack {
                        TextField("絵", text: $item.icon).frame(width: 44)
                        TextField("名前", text: $item.name)
                        Picker("形", selection: Binding(get: { item.model ?? "" }, set: { item.model = $0.isEmpty ? nil : $0 })) {
                            Text("なし").tag("")
                            ForEach(PartCatalog.models, id: \.value) { Text($0.label).tag($0.value) }
                        }
                        .labelsHidden()
                    }
                }
                .onDelete { idx in model.update { $0.items.remove(atOffsets: idx) } }
                Button("＋ アイテムを足す") { model.addItem() }
            }

            Section("旗と数の記憶") {
                ForEach(model.course.flags, id: \.self) { Text("🚩 \($0)") }
                    .onDelete { idx in model.update { $0.flags.remove(atOffsets: idx) } }
                HStack {
                    TextField("新しい旗の名前（例 f_door）", text: $newFlag)
                    Button("足す") { model.addFlag(newFlag); newFlag = "" }
                }
                ForEach(model.course.counters, id: \.self) { Text("🔢 \($0)") }
                    .onDelete { idx in model.update { $0.counters.remove(atOffsets: idx) } }
                HStack {
                    TextField("新しい数の名前（例 c_knock）", text: $newCounter)
                    Button("足す") { model.addCounter(newCounter); newCounter = "" }
                }
            }

            Section {
                NavigationLink(value: EditRoute.validation) {
                    let r = report
                    Label("検証：エラー \(r.errors.count)・注意 \(r.warnings.count)",
                          systemImage: r.isPlayable ? "checkmark.seal" : "exclamationmark.triangle")
                        .foregroundStyle(r.isPlayable ? PlayStyle.green : PlayStyle.red)
                }
                Button("▶︎ 試しに遊ぶ") { tryPlay() }
                // AI のボタンは、AI を作る段階まで押せない表示にする（screens.md）
                Button("✨ 文で書く（AI・準備中）") {}.disabled(true)
            }
        }
        .navigationTitle(model.course.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("保存") { save(force: false) }.bold() }
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
        }
        .alert("エラーがあります", isPresented: Binding(get: { saveReport != nil }, set: { if !$0 { saveReport = nil } })) {
            Button("このまま保存") { save(force: true) }
            Button("やめる", role: .cancel) {}
        } message: {
            Text("エラー \(saveReport?.errors.count ?? 0) 件。保存はできますが、直すまで遊べません。\n" +
                 (saveReport?.errors.prefix(3).map(\.message) ?? []).joined(separator: "\n"))
        }
        .alert("このコースはまだ遊べません", isPresented: Binding(get: { playBlocked != nil }, set: { if !$0 { playBlocked = nil } })) {
            Button("OK") {}
        } message: {
            Text("エラーを直してから遊んでね。\n" + (playBlocked?.errors.prefix(3).map(\.message) ?? []).joined(separator: "\n"))
        }
        .alert(savedMessage ?? "", isPresented: Binding(get: { savedMessage != nil }, set: { if !$0 { savedMessage = nil } })) {
            Button("OK") {}
        }
        .fullScreenCover(item: $playing) { vm in
            PlayRootView(vm: vm, onExit: { playing = nil })
        }
        .onChange(of: model.course, initial: true) { report = Validator.validate(model.course) }

    }

    private func modeLabel(_ m: PlaceMode) -> String {
        switch m {
        case .surface: "面"
        case .forward: "前方"
        case .hand: "手元"
        }
    }

    /// 保存前の自動チェック
    private func save(force: Bool) {
        let r = Validator.validate(model.course)
        if !force && !r.isPlayable {
            saveReport = r
            return
        }
        do {
            try store.save(model.course)
            model.dirty = false
            savedMessage = r.isPlayable ? "保存しました" : "保存しました（エラーを直すまで遊べません）"
        } catch {
            savedMessage = "保存できませんでした"
        }
    }

    private func tryPlay() {
        let r = report
        guard r.isPlayable else {
            playBlocked = r
            return
        }
        try? store.save(model.course)
        model.dirty = false
        playing = PlayViewModel(course: model.course, store: store, ar: ar)
    }
}

/// コースの名前・物語・制限時間
struct CourseInfoView: View {
    var model: EditorModel

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                TextField("タイトル（例 消えた宝箱の鍵）", text: Binding(
                    get: { model.course.title == "新しいコース" ? "" : model.course.title },
                    set: { model.course.title = $0 }
                ))
            } header: {
                Text("コースの名前")
            } footer: {
                Text("例：消えた宝箱の鍵")
            }
            Section {
                TextField("物語", text: $model.course.story, axis: .vertical)
                    .lineLimit(3...8)
            } header: {
                Text("物語")
            } footer: {
                Text("遊ぶ人が最初に読む文。何が起きて、何をすれば脱出できるのかを書こう。")
            }
            Section("制限時間") {
                Stepper(value: minutes, in: 0...120, step: 5) {
                    Text(minutesText)
                }
            }
        }
        .navigationTitle("コースの名前と物語")
    }

    private var minutes: Binding<Int> {
        Binding(
            get: { (model.course.timeLimitSec ?? 0) / 60 },
            set: { m in model.course.timeLimitSec = m == 0 ? nil : m * 60 }
        )
    }

    private var minutesText: String {
        guard let sec = model.course.timeLimitSec else { return "なし" }
        return "\(sec / 60)分"
    }
}

/// 流れ図のターンの箱
struct TurnBox: View {
    var index: Int
    var turn: Turn

    var body: some View {
        let ok = Answers.joinMatchesOfficial(turn)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("\(index + 1). \(turn.title)").bold()
                Spacer()
                Text(turn.answers.first ?? "").font(.system(size: 14, weight: .bold)).foregroundStyle(PlayStyle.blue)
                Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(ok ? PlayStyle.green : PlayStyle.red)
            }
            HStack(spacing: 4) {
                ForEach(turn.questions, id: \.id) { q in
                    Text(q.title)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(q.kind == .gimmick ? PlayStyle.gold : PlayStyle.blue, in: Capsule())
                }
            }
        }
        .padding(.vertical, 4)
    }
}
