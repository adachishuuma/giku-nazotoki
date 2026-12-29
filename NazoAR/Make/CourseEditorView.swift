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
        case .prop(let id): PropEditView(model: model, propID: id)
        case .itemChange(let id): ItemChangeEditView(model: model, changeID: id)
        case .placement(let id): PlacementView(model: model, focus: id)
        case .alignArt(let id): AlignSetupView(model: model, placeID: id)
        case .thing(let id): ThingEditView(model: model, thingID: id)
        case .validation: ValidationView(model: model)
        case .courseInfo: CourseInfoView(model: model)
        case .details: CourseDetailsView(model: model)
        }
    }
}

/// 作る画面 A：完成したコースの全体。上から「遊べるか → 謎の流れ → 部屋 → 仕掛け」の順に並べ、
/// たまにしか使わないものは「くわしい設定」（CourseDetailsView）に分ける。
struct CourseEditorView: View {
    @Environment(CourseStore.self) private var store
    @Environment(ARController.self) private var ar
    var model: EditorModel
    @State private var saveReport: ValidationReport?
    /// 試しに遊ぼうとしたが、エラーで遊べない
    @State private var playBlocked: ValidationReport?
    @State private var playing: PlayViewModel?
    @State private var savedMessage: String?
    /// 検証は重い（詰みのチェックで状態を広げる）ので、コースが変わったときだけ行う
    @State private var report = ValidationReport(issues: [])
    @State private var editMode: EditMode = .inactive
    /// 消してよいか聞いているターン（中の小問も消えるので、必ず聞く）
    @State private var deletingTurn: Turn?
    @State private var deletingGimmick: Gimmick?
    /// 作っておいた仕掛けから選んでいる
    @State private var pickingGimmick = false
    @State private var deletingProp: TimeProp?

    var body: some View {
        List {
            overviewSection
            if !report.isPlayable { fixSection }
            flowSection
            roomSection
            memoSection
            RoomTimeSection(model: model) { deletingProp = $0 }
            gimmickSection
            Section {
                NavigationLink(value: EditRoute.details) {
                    EditorRow(icon: "slider.horizontal.3", color: .gray, title: "くわしい設定",
                              detail: "置き場所の名前・アイテム・旗と数の記憶")
                }
            }
        }
        .environment(\.editMode, $editMode)
        .sheet(isPresented: $pickingGimmick) { GimmickPickerSheet(model: model) }
        .navigationTitle("コースを直す")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(model.dirty ? "保存" : "保存ずみ") { save(force: false) }
                    .bold()
                    .disabled(!model.dirty)
            }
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
        .alert("「\(deletingTurn?.title ?? "")」を消しますか？",
               isPresented: Binding(get: { deletingTurn != nil }, set: { if !$0 { deletingTurn = nil } }),
               presenting: deletingTurn) { t in
            Button("消す", role: .destructive) { model.update { $0.removeTurn(t.id) } }
            Button("やめる", role: .cancel) {}
        } message: { t in
            Text("中の小問 \(t.questions.count) 問も消えます。")
        }
        .alert("「\(deletingGimmick?.title ?? "")」を消しますか？",
               isPresented: Binding(get: { deletingGimmick != nil }, set: { if !$0 { deletingGimmick = nil } }),
               presenting: deletingGimmick) { g in
            Button("消す", role: .destructive) { model.update { $0.gimmicks.removeAll { $0.id == g.id } } }
            Button("やめる", role: .cancel) {}
        } message: { _ in
            Text("元に戻せません。")
        }
        .alert("「\(deletingProp?.name ?? "")」を消しますか？",
               isPresented: Binding(get: { deletingProp != nil }, set: { if !$0 { deletingProp = nil } }),
               presenting: deletingProp) { p in
            Button("消す", role: .destructive) { model.update { $0.removeProp(p.id) } }
            Button("やめる", role: .cancel) {}
        } message: { _ in
            Text("時刻ごとの姿も消えます。元に戻せません。")
        }
        .fullScreenCover(item: $playing) { vm in
            PlayRootView(vm: vm, onExit: { playing = nil })
        }
        .onChange(of: model.course, initial: true) { report = Validator.validate(model.course) }
    }

    // MARK: 上から順の部品

    private var overviewSection: some View {
        Section {
            NavigationLink(value: EditRoute.courseInfo) { Text(model.course.title).font(.title3.bold()).padding(.vertical, 4) }
            nextButton.padding(.vertical, 6)
            if report.isPlayable, !report.warnings.isEmpty {
                NavigationLink(value: EditRoute.validation) {
                    Label("気をつける所が \(report.warnings.count) つ", systemImage: "info.circle").font(.subheadline)
                }
            }
        }
    }

    /// 次にやること 1 つだけを大きなボタンにする：直す → 置く → 地図を保存 → 試しに遊ぶ
    @ViewBuilder
    private var nextButton: some View {
        let unplaced = model.course.places.filter { !CreationGuide.isPlaced($0.id, course: model.course, ar: ar) }
        if !report.isPlayable {
            Label("下の赤い所を直そう", systemImage: "wrench.and.screwdriver.fill").font(.headline).foregroundStyle(PlayStyle.redText)
        } else if ar.isSupported, let first = unplaced.first {
            NavigationLink(value: EditRoute.placement(first.id)) {
                Label("部屋に置こう（あと \(unplaced.count)）", systemImage: "mappin.and.ellipse").font(.headline).foregroundStyle(PlayStyle.goldText)
            }
        } else if ar.isSupported, !store.hasWorldMap(model.course.id) {
            NavigationLink(value: EditRoute.placement(nil)) {
                Label("部屋の地図を保存しよう", systemImage: "map.fill").font(.headline).foregroundStyle(PlayStyle.goldText)
            }
        }
        if report.isPlayable {
            Button { tryPlay() } label: { Label("試しに遊ぶ", systemImage: "play.fill") }
                .buttonStyle(PrimaryButtonStyle())
        }
    }

    /// エラーから、直す画面へそのまま行ける
    private var fixSection: some View {
        Section("先に直そう") {
            ForEach(report.errors.prefix(3)) { issue in
                NavigationLink(value: model.title(of: issue.location) ?? .validation) {
                    Label(issue.message, systemImage: "wrench.and.screwdriver.fill")
                        .font(.subheadline).foregroundStyle(PlayStyle.redText)
                }
            }
            if report.errors.count > 3 {
                NavigationLink("ぜんぶ見る（\(report.errors.count) つ）", value: EditRoute.validation).font(.subheadline)
            }
        }
    }

    private var flowSection: some View {
        Section {
            ForEach(Array(model.course.turns.enumerated()), id: \.element.id) { i, t in
                NavigationLink(value: EditRoute.turn(t.id)) {
                    TurnBox(index: i, turn: t, course: model.course)
                }
                .swipeToDelete { deletingTurn = t }
            }
            .onMove { from, to in model.update { $0.turns.move(fromOffsets: from, toOffset: to) } }
            .onDelete { idx in deletingTurn = idx.first.map { model.course.turns[$0] } }
            Button { model.addTurn() } label: { Label("ターンを足す", systemImage: "plus.circle.fill") }
            NavigationLink(value: EditRoute.finale) {
                let f = model.course.finale.asQuestion
                VStack(alignment: .leading, spacing: 6) {
                    Text("🏁 大謎").font(.headline)
                    QuestionLine(question: f, title: nil, placed: CreationGuide.isPlaced(f.place, course: model.course, ar: ar))
                }
                .padding(.vertical, 4)
            }
        } header: {
            HStack {
                Text("謎の流れ（上から順に遊ぶ）")
                Spacer()
                if model.course.turns.count > 1 || editMode.isEditing {
                    Button(editMode.isEditing ? "おわる" : "並べ替え") {
                        withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                    }
                    .font(.subheadline.bold())
                    .buttonStyle(TextButtonStyle())
                }
            }
            .textCase(nil)
        } footer: {
            Text("ターンは 左にスワイプで消せます。小問は、ターンを開いてから 左にスワイプ。")
        }
    }

    private var roomSection: some View {
        let places = model.course.places
        let placed = places.filter { CreationGuide.isPlaced($0.id, course: model.course, ar: ar) }.count
        let hasMap = store.hasWorldMap(model.course.id)
        return Section("部屋") {
            NavigationLink(value: EditRoute.placement(nil)) {
                EditorRow(icon: "arkit", color: PlayStyle.blue, title: "部屋に置く（AR）",
                          detail: places.isEmpty ? "置き場所はまだないよ"
                              : "\(places.count) か所のうち \(placed) か所 置いた・部屋の地図\(hasMap ? "あり" : "はまだ")")
            }
            ForEach(places.filter { $0.align != nil }, id: \.id) { p in
                NavigationLink(value: EditRoute.alignArt(p.id)) {
                    EditorRow(icon: "camera.viewfinder", color: PlayStyle.gold, title: "そろう絵：\(p.align?.text ?? "絵")",
                              detail: "\(p.label)・破片 \(p.align?.pieces ?? 0) 個")
                }
            }
            NavigationLink(value: EditRoute.alignArt(nil)) {
                EditorRow(icon: "camera.viewfinder", color: PlayStyle.gold, title: "そろう絵を置く（カメラ）",
                          detail: "決めた場所から撮ったときだけ、散らばった破片が 1 枚の絵になる")
            }
            ForEach(model.course.allThings) { t in
                NavigationLink(value: EditRoute.thing(t.id)) {
                    EditorRow(icon: "figure.wave", color: .purple, title: "物：\(t.label)",
                              detail: "\(model.course.place(t.place)?.label ?? "置き場所なし")・\(t.behavior.effectiveVisibility.label)")
                }
            }
            NavigationLink(value: EditRoute.thing(nil)) {
                EditorRow(icon: "figure.wave", color: .purple, title: "物を置く",
                          detail: "幽霊・猫・矢印など。写り方・動き・しゃべるを決められる")
            }
        }
    }

    /// 部屋に置くメモ（拾うと持ち物に入る手がかり）
    private var memoSection: some View {
        let course = model.course
        return Section {
            ForEach(course.memos, id: \.id) { m in
                let placed = m.place.map { CreationGuide.isPlaced($0, course: course, ar: ar) } ?? false
                NavigationLink(value: EditRoute.placement(m.place)) {
                    EditorRow(icon: "note.text", color: PlayStyle.gold,
                              title: (m.text ?? "").isEmpty ? "（まだ何も書いていないメモ）" : (m.text ?? ""),
                              detail: "\(course.question(ofMemo: m.id)?.title ?? "")の手がかり・\(placed ? "部屋に置いた" : "まだ置いていない（タップして AR で置く）")")
                }
            }
            .onDelete { idx in
                let ids = idx.map { course.memos[$0].id }
                model.update { c in ids.forEach { c.removeMemo($0) } }
            }
            Menu {
                ForEach(course.allQuestions, id: \.id) { q in
                    Button(q.title) {
                        let place = model.addPlace(label: "\(q.title)のメモの場所")
                        model.update { $0.addMemo(to: q.id, text: course.memoExample(for: q.id), place: place) }
                    }
                }
            } label: {
                Label("メモを足す（どの謎の手がかり？）", systemImage: "note.text.badge.plus")
            }
        } header: {
            Text("持ち物のメモ")
        } footer: {
            Text("メモは部屋に置かれ、遊ぶ人がタップすると拾えて、持ち物に入ります。文は、それぞれの謎の画面の「手がかりのメモ」で直せます。")
        }
    }

    private var gimmickSection: some View {
        let handMade = model.course.gimmicks.filter { !Reveal.isTemplateGimmick($0.id) && !Course.isMemoGimmick($0.id) && !Course.isClueGimmick($0.id) && !Course.isPropGimmick($0.id) }
        return Section {
            ForEach(model.course.allQuestions.filter { model.course.reveal(of: $0.id) != nil }, id: \.id) { q in
                if let r = model.course.reveal(of: q.id) {
                    NavigationLink(value: q.id == model.course.finale.id ? EditRoute.finale : .question(q.id)) {
                        EditorRow(icon: r.style.icon, color: PlayStyle.gold, title: q.title, detail: r.style.label)
                    }
                }
            }
            ForEach(handMade, id: \.id) { g in
                NavigationLink(value: EditRoute.gimmick(g.id)) {
                    EditorRow(icon: "gearshape.fill", color: PlayStyle.gold, title: g.title,
                              detail: PartCatalog.summary(JSONValue.from(g.trigger), family: .trigger, course: model.course))
                }
                .swipeToDelete { deletingGimmick = g }
            }
            .onDelete { idx in deletingGimmick = idx.first.map { handMade[$0] } }
            Button { model.addGimmick() } label: { Label("仕掛けを自分で組み立てる", systemImage: "plus.circle.fill") }
            Button { pickingGimmick = true } label: { Label("作っておいた仕掛けから選ぶ", systemImage: "tray.and.arrow.down.fill") }
        } header: {
            Text("仕掛け")
        } footer: {
            Text("かんたんに付けるなら、謎を開いて「謎の出し方」から選ぼう。")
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
        // 保存できなかったときは「保存ずみ」にしない（試しに遊ぶことはできる）
        if (try? store.save(model.course)) != nil { model.dirty = false }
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
                TextField("ここに物語を書く", text: $model.course.story, axis: .vertical)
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

/// 絵・名前・説明の 1 行
struct EditorRow: View {
    var icon: String
    var color: Color
    var title: String
    var detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(color, in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// 流れ図のターンの箱：中の小問と、まだ足りないものを見せる
struct TurnBox: View {
    @Environment(ARController.self) private var ar
    var index: Int
    var turn: Turn
    var course: Course

    var body: some View {
        let ok = Answers.joinMatchesOfficial(turn)
        VStack(alignment: .leading, spacing: 8) {
            Text("\(index + 1). \(turn.title)").font(.headline)
            ForEach(turn.questions, id: \.id) { q in
                QuestionLine(question: q, title: q.title, placed: CreationGuide.isPlaced(q.place, course: course, ar: ar))
            }
            Label(ok ? "つなぐと「\(turn.answers.first ?? "")」" : "答えがつながっていないよ",
                  systemImage: ok ? "link" : "exclamationmark.triangle.fill")
                .font(.footnote.bold())
                .foregroundStyle(ok ? Color.primary : PlayStyle.redText)
        }
        .padding(.vertical, 6)
    }
}

/// 小問 1 つ分の行：できていれば ✓、足りなければ何が足りないか
struct QuestionLine: View {
    var question: Question
    var title: String?
    var placed: Bool

    var body: some View {
        let missing = CreationGuide.missing(question)
        let todo = missing.isEmpty ? (placed ? nil : "まだ部屋に置いていない") : "\(missing.joined(separator: "・"))がまだ"
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: todo == nil ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(todo == nil ? PlayStyle.green : .secondary)
                .accessibilityLabel(todo == nil ? "できた" : "まだ")
            VStack(alignment: .leading, spacing: 1) {
                if let title { Text(title).font(.subheadline.bold()) }
                if missing.contains("問題の文") == false {
                    Text(question.prompt.text).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                if let todo { Text(todo).font(.footnote).foregroundStyle(PlayStyle.redText) }
            }
        }
    }
}
