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

    var body: some View {
        List {
            overviewSection
            if !report.isPlayable { fixSection }
            flowSection
            roomSection
            gimmickSection
            Section {
                NavigationLink(value: EditRoute.details) {
                    EditorRow(icon: "slider.horizontal.3", color: .gray, title: "くわしい設定",
                              detail: "置き場所の名前・アイテム・旗と数の記憶")
                }
            }
        }
        .environment(\.editMode, $editMode)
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
        .fullScreenCover(item: $playing) { vm in
            PlayRootView(vm: vm, onExit: { playing = nil })
        }
        .onChange(of: model.course, initial: true) { report = Validator.validate(model.course) }
    }

    // MARK: 上から順の部品

    private var overviewSection: some View {
        Section {
            NavigationLink(value: EditRoute.courseInfo) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.course.title).font(.title3.bold())
                    Text(model.course.story.isEmpty ? "物語がまだないよ。タップして書こう" : model.course.story)
                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                    Label(model.course.timeLimitSec.map { "\($0 / 60)分" } ?? "時間制限なし", systemImage: "timer")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            VStack(spacing: 10) {
                Label(report.isPlayable ? "遊べます" : "直す所が \(report.errors.count) つあります",
                      systemImage: report.isPlayable ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(report.isPlayable ? PlayStyle.greenText : PlayStyle.redText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { tryPlay() } label: { Label("試しに遊ぶ", systemImage: "play.fill") }
                    .buttonStyle(PrimaryButtonStyle(color: report.isPlayable ? PlayStyle.blue : .gray))
            }
            .padding(.vertical, 6)
            if report.isPlayable, !report.warnings.isEmpty {
                NavigationLink(value: EditRoute.validation) {
                    Label("気をつける所が \(report.warnings.count) つあります", systemImage: "info.circle").font(.subheadline)
                }
            }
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
        }
    }

    private var gimmickSection: some View {
        let handMade = model.course.gimmicks.filter { !Reveal.isTemplateGimmick($0.id) }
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
            }
            .onDelete { idx in deletingGimmick = idx.first.map { handMade[$0] } }
            Button { model.addGimmick() } label: { Label("仕掛けを自分で組み立てる", systemImage: "plus.circle.fill") }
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
