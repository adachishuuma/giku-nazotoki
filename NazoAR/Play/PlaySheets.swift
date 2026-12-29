import NazoCore
import PencilKit
import SwiftUI

// MARK: - 謎カード（画面4）

struct QuestionSheet: View {
    var vm: PlayViewModel
    var questionID: String
    @State private var text = ""
    @State private var shake: CGFloat = 0
    @State private var wrong = false
    @State private var canvas = PKCanvasView()
    @FocusState private var focused: Bool

    var body: some View {
        let q = vm.displayQuestion(questionID)
        let solved = vm.state.isSolved(questionID)
        // ブラックライトで浮かんだ謎は、見えないインクが紫に光っているように見せる
        let uv = vm.course.reveal(of: questionID)?.style == .blacklight
        GeometryReader { geo in
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Image(systemName: questionID == vm.course.finale.id ? "crown.fill" : vm.course.turn(questionID) != nil ? "lock.fill" : "scroll.fill")
                        .foregroundStyle(MapPaper.red)
                        .accessibilityHidden(true)
                    Text(q?.title ?? "").font(MapPaper.font(.title2)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    SheetCloseButton { vm.sheet = nil }
                }
                if let q {
                    let scale = max(0.1, (geo.size.width - 40) / ProblemPaper.width)
                    ProblemPaper(prompt: q.prompt, scale: scale, marks: solved ? nil : Binding(
                        get: { vm.puzzleMarks[questionID] ?? [:] }, set: { vm.puzzleMarks[questionID] = $0 }
                    ), note: q.kind == .gimmick && !solved ? "部屋に ひみつが かくれているかも…" : nil, uv: uv)
                    // ノートの画面で問題に書きこんだもの。ここでは見るだけで、指は下のますに通す
                    .overlay {
                        if let data = vm.cardNote(questionID) {
                            CanvasView(canvas: canvas, data: data, tool: PenTool.red.pkTool, scale: scale) { _ in }
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                }
                if !solved {
                    Button { vm.openNote(for: questionID) } label: {
                        Label("問題やノートに書く", systemImage: "pencil.tip.crop.circle").font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: PlayStyle.minTap)
                            .background(.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MapPaper.ink.opacity(0.4)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                if solved {
                    HStack {
                        Text("答え")
                        Text(q?.answers.first ?? "").font(MapPaper.font(.title2)).kerning(4)
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(PlayStyle.green)
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    HStack(spacing: 10) {
                        TextField("", text: $text, prompt: Text("答えを入れてね").foregroundStyle(MapPaper.ink.opacity(0.6)))
                            .font(.headline)
                            .kerning(2)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 48)
                            .background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MapPaper.ink.opacity(0.6), lineWidth: 1.5))
                            .focused($focused)
                            .submitLabel(.done)
                            .onSubmit(submit)
                            .modifier(ShakeEffect(amount: shake))
                        let empty = text.trimmingCharacters(in: .whitespaces).isEmpty
                        Button(action: submit) {
                            Text("答える").font(.headline).foregroundStyle(.white)
                                .padding(.horizontal, 18)
                                .frame(minHeight: 48)
                                .background(MapPaper.red.opacity(empty ? 0.45 : 1), in: RoundedRectangle(cornerRadius: 10))
                        }
                        .disabled(empty)
                    }
                    if wrong {
                        Label("ちがうみたい", systemImage: "xmark.circle.fill").font(.footnote.bold()).foregroundStyle(MapPaper.red)
                    }
                    HStack {
                        Spacer()
                        if let q, !q.hints.isEmpty {
                            Button("💡ヒント \(vm.hintsShown(questionID))/\(q.hints.count)") { vm.open(.hint(questionID)) }
                        }
                    }
                    .buttonStyle(TextButtonStyle(color: MapPaper.ink))
                    .padding(.horizontal, -12)
                }
            }
            .padding(20)
            .foregroundStyle(MapPaper.ink)
        }
        }
        // 紙はいつも明るい色なので、暗い画面の設定でも文字を濃いままにする
        .environment(\.colorScheme, .light)
        .onChange(of: vm.wrongCount) {
            wrong = true
            withAnimation(.linear(duration: 0.4)) { shake += 1 }
        }
    }

    private func submit() {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        wrong = false
        vm.answer(questionID, text: text)
    }
}

/// 入力欄を左右に揺らす
struct ShakeEffect: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(amount * .pi * 6), y: 0))
    }
}

// MARK: - ヒント（画面12）

struct HintSheet: View {
    var vm: PlayViewModel
    var questionID: String?
    @State private var selected: String?
    @State private var confirmAnswer = false
    @State private var answerShown = false

    var body: some View {
        let id = selected ?? questionID
        let question = id.flatMap { vm.displayQuestion($0) }
        // 仕掛けでかくれている謎なら、問題のヒントの代わりに、仕掛けのヒントを出す
        let hidden = id.flatMap { vm.gimmickHints($0) }
        let hints = hidden ?? question?.hints ?? []
        let key = hidden == nil ? id ?? "" : "gimmick:\(id ?? "")"
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                Text(question.map { "💡 ヒント（\($0.title)）" } ?? "どの謎のヒント？").font(PlayStyle.title)
                    .frame(maxWidth: .infinity, minHeight: PlayStyle.minTap, alignment: .leading)
                SheetCloseButton { vm.sheet = nil }
            }
            if let q = question {
                if hints.isEmpty {
                    Text("この謎にはヒントがありません").foregroundStyle(.secondary)
                } else {
                    let shown = vm.hintsShown(key)
                    ForEach(0..<min(shown, hints.count), id: \.self) { i in
                        HStack(alignment: .top) {
                            Text("ヒント\(i + 1)").bold()
                            Text(hints[i])
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(PlayStyle.gold.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
                    }
                    if shown < hints.count {
                        Button("ヒント\(shown + 1)を見る") { vm.revealHint(key) }
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                    }
                    if answerShown {
                        Text("答え：\(q.answers.first ?? "")").font(.system(size: 20, weight: .bold))
                    }
                }
            } else {
                let list = openQuestions
                if list.isEmpty {
                    Text("出ている謎は全部解けたよ。地図の「こたえ」を見てみよう").foregroundStyle(.secondary)
                }
                ForEach(list, id: \.id) { q in
                    Button {
                        selected = q.id
                    } label: {
                        HStack {
                            Text(q.title)
                            if vm.gimmickHints(q.id) != nil { Text("まだ かくれている").font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                        .frame(minHeight: PlayStyle.minTap)
                        .contentShape(Rectangle())
                    }
                }
            }
            }
            .padding(20)
        }
        .safeAreaInset(edge: .bottom) {
            if !hints.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("ヒントを見た回数は、クリア画面に表示されます").font(PlayStyle.small).foregroundStyle(.secondary)
                    HStack {
                        Button("閉じる") { vm.sheet = nil }.buttonStyle(.bordered)
                        Spacer()
                        if hidden == nil {
                            Button("答えを見る") { confirmAnswer = true }
                                .buttonStyle(.bordered)
                                .disabled(vm.hintsShown(key) < hints.count || answerShown)
                        }
                    }
                    .controlSize(.large)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Color(.systemBackground))
            }
        }
        .confirmationDialog("答えを見ると記録に残るよ。見る？", isPresented: $confirmAnswer, titleVisibility: .visible) {
            Button("見る") {
                answerShown = true
                vm.showAnswer()
            }
            Button("やめる", role: .cancel) {}
        }
    }

    /// 解けていない謎（仕掛けでかくれている謎と、前のターンの残りも。そこでカギをもらうことがあるため）
    private var openQuestions: [Question] {
        let ids = Set(vm.engine.mapSpots(in: vm.state).filter { $0.kind != .gate && ($0.status == .open || $0.status == .gimmick) }.map(\.id))
        return vm.course.allQuestions.filter { ids.contains($0.id) }
    }
}

// MARK: - 地図・こたえ・ノート（画面13）

struct MemoSheet: View {
    @Bindable var vm: PlayViewModel

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Picker("ページ", selection: $vm.memoTab) {
                    ForEach(PlayViewModel.MemoTab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                SheetCloseButton { vm.sheet = nil }
            }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.top, 16)
            switch vm.memoTab {
            case .map: TreasureMapView(vm: vm)
            case .answers: AnswersPage(vm: vm)
            case .note: NotebookView(vm: vm)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// 解いた答えと、ターンの答えに使う印の文字
private struct AnswersPage: View {
    var vm: PlayViewModel
    @State private var expanded: Set<String> = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("\(vm.memoTurn?.title ?? "")のこたえ").font(PlayStyle.title)
                if let turn = vm.memoTurn {
                    turnMemo(turn, current: true)
                }
                let past = vm.course.turns.filter { $0.id != vm.memoTurn?.id && vm.state.isSolved($0.id) }
                ForEach(past, id: \.id) { t in
                    DisclosureGroup(isExpanded: Binding(
                        get: { expanded.contains(t.id) },
                        set: { if $0 { expanded.insert(t.id) } else { expanded.remove(t.id) } }
                    )) {
                        turnMemo(t, current: false)
                    } label: {
                        Text("\(t.title)（\(t.answers.first ?? "")）").bold()
                    }
                }
            }
            .padding(20)
        }
    }

    @ViewBuilder
    private func turnMemo(_ turn: Turn, current: Bool) -> some View {
        let solvedCount = turn.questions.filter { vm.state.isSolved($0.id) }.count
        VStack(alignment: .leading, spacing: 12) {
            if current {
                Text(solvedCount == turn.questions.count ? "\(turn.questions.count)つの答えがそろった" : "あと\(turn.questions.count - solvedCount)つ")
                    .foregroundStyle(.secondary)
            }
            if solvedCount == 0 {
                Text("解いた答えがここにたまるよ").foregroundStyle(.secondary)
            }
            ForEach(turn.questions, id: \.id) { q in
                HStack {
                    Text(q.title)
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 80, alignment: .leading)
                    if vm.state.isSolved(q.id) {
                        let picked = turn.join.picks.filter { $0.question == q.id }.map { $0.index - 1 }
                        ForEach(Array(Answers.letters(of: q.answers.first ?? "").enumerated()), id: \.offset) { i, ch in
                            Text(String(ch))
                                .font(.system(size: 18, weight: .bold))
                                .frame(minWidth: 26, minHeight: 30)
                                .foregroundStyle(picked.contains(i) ? .black : .primary)
                                .background(picked.contains(i) ? PlayStyle.gold : .clear, in: RoundedRectangle(cornerRadius: 5))
                        }
                    } else {
                        Text("？？？").foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
            if current && solvedCount > 0 {
                Text(turn.clue == nil ? "印の文字を順に並べると…" : "印の文字を順に並べると、ヒントが…").font(PlayStyle.small).foregroundStyle(.secondary)
                Text(joinedPreview(turn))
                    .font(.system(size: 26, weight: .bold))
                    .kerning(6)
                    .foregroundStyle(PlayStyle.blueText)
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                if !vm.state.isSolved(turn.id) && vm.state.currentTurn == turn.id {
                    Button("ひらめいた！ 入力する") { vm.open(.question(turn.id)) }
                        .buttonStyle(PrimaryButtonStyle())
                }
            }
        }
    }

    /// 解けた小問の印の文字だけ並べる（★並べた結果まで見せるかは難しさの設定で。今は見せる）
    private func joinedPreview(_ turn: Turn) -> String {
        turn.join.picks.map { p in
            guard vm.state.isSolved(p.question), let q = turn.questions.first(where: { $0.id == p.question }),
                  let ch = try? Answers.pick(from: q, index: p.index) else { return "？" }
            return String(ch)
        }.joined()
    }
}

// MARK: - 持ち物（画面10）

struct InventorySheet: View {
    var vm: PlayViewModel
    @State private var selected: String?
    @State private var table: [String] = []
    @State private var result: String?
    @State private var nothing = false
    @State private var tab = Tab.items

    enum Tab: String, CaseIterable, Identifiable {
        case items = "持ち物"
        case photos = "写真"
        var id: String { rawValue }
    }

    var body: some View {
        let items = vm.state.inventory
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("🎒 持ち物").font(PlayStyle.title)
                    Spacer()
                    SheetCloseButton { vm.sheet = nil }
                }
                if vm.hasCamera || !vm.photos.isEmpty {
                    Picker("", selection: $tab) {
                        ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                if tab == .photos {
                    PhotoGrid(vm: vm) { id in placeOnTable(id) }
                    Text("写真も 合わせる台に 置けるよ").font(PlayStyle.small).foregroundStyle(.secondary)
                } else {
                itemsPage(items)
                }
                tableArea(items)
            }
            .padding(20)
        }
        .onAppear {
            if let id = vm.pendingTablePhoto {
                vm.pendingTablePhoto = nil
                tab = .photos
                placeOnTable(id)
            }
        }
    }

    private func isPhoto(_ id: String) -> Bool { vm.state.photo(id) != nil }

    private func placeOnTable(_ id: String) {
        guard table.count < 4, !table.contains(id) else { return }
        table.append(id)
        nothing = false
    }

    @ViewBuilder private func itemsPage(_ items: [String]) -> some View {
                if items.isEmpty {
                    Text("まだ何も持っていない").foregroundStyle(.secondary)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
                    ForEach(0..<max(8, items.count), id: \.self) { i in
                        let id = i < items.count ? items[i] : nil
                        let def = id.flatMap { vm.course.item($0) }
                        Text(def?.icon ?? "")
                            .font(.system(size: 22))
                            .frame(maxWidth: .infinity, minHeight: 68)
                            .background(id != nil && selected == id ? PlayStyle.gold.opacity(0.2) : Color(.systemGray5),
                                        in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(id != nil && selected == id ? PlayStyle.gold : .clear, lineWidth: 2))
                            .onTapGesture { if let id { selected = id } }
                            .draggable(id ?? "") { Text(def?.icon ?? "").font(.largeTitle) }
                            .accessibilityLabel(def?.name ?? "空き")
                            .accessibilityAddTraits(id == nil ? [] : .isButton)
                    }
                }
                if let s = selected, let def = vm.course.item(s), items.contains(s), Course.isMemo(s) {
                    // メモは読むだけ（部屋で使わない。使うとまちがいに数えられてしまうため）
                    VStack(alignment: .leading, spacing: 8) {
                        Text("📝 メモ").font(.system(size: 17, weight: .bold))
                        Text(def.text ?? "")
                            .font(MapPaper.font(.title3))
                            .lineSpacing(6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background { MapFrame() }
                    }
                } else if let s = selected, let def = vm.course.item(s), items.contains(s), s == cameraItemID {
                    // カメラは部屋の物に使わない（まちがいに数えられないように）。撮るモードにする
                    HStack {
                        Text("\(def.icon) \(def.name)").font(.system(size: 17, weight: .bold))
                        Spacer()
                        Button("カメラで撮る") { vm.enterCamera() }
                            .buttonStyle(.borderedProminent)
                            .tint(PlayStyle.blue)
                    }
                } else if let s = selected, let def = vm.course.item(s), items.contains(s) {
                    HStack {
                        Text("\(def.icon) \(def.name)").font(.system(size: 17, weight: .bold))
                        Spacer()
                        Button("台に置く") { if table.count < 4 && !table.contains(s) { table.append(s) } }
                            .buttonStyle(.bordered)
                            .disabled(table.count >= 4 || table.contains(s))
                        Button("部屋で使う") {
                            vm.heldItem = s
                            vm.sheet = nil
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(PlayStyle.blue)
                    }
                }
    }

    @ViewBuilder private func tableArea(_ items: [String]) -> some View {
                VStack(spacing: 10) {
                    HStack(spacing: 0) {
                        if table.isEmpty {
                            Text("合わせる台（ドラッグか「台に置く」）").foregroundStyle(.secondary)
                        }
                        ForEach(Array(table.enumerated()), id: \.offset) { i, id in
                            // 写真どうしは、すき間なく横につなげて 1 枚の長い絵のように。アイテムは「＋」でつなぐ
                            if i > 0 && !(isPhoto(id) && isPhoto(table[i - 1])) { Text("＋").bold().padding(.horizontal, 6) }
                            if isPhoto(id) {
                                tablePhoto(id, index: i)
                            } else {
                                Text(vm.course.item(id)?.icon ?? "").font(.system(size: 28))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 70)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(PlayStyle.gold, style: StrokeStyle(lineWidth: 2, dash: [6])))
                    .dropDestination(for: String.self) { ids, _ in
                        for raw in ids {
                            let id = raw.hasPrefix("photo:") ? String(raw.dropFirst("photo:".count)) : raw
                            if !id.isEmpty && (items.contains(id) || isPhoto(id)) { placeOnTable(id) }
                        }
                        return true
                    }
                    HStack {
                        Button("戻す") { table = []; nothing = false }.buttonStyle(.bordered).disabled(table.isEmpty)
                        Button("合わせる") { combine() }
                            .buttonStyle(.borderedProminent)
                            .tint(PlayStyle.blue)
                            .disabled(table.count < 2)
                    }
                    .controlSize(.large)
                    if nothing {
                        Text("何も起きない…").foregroundStyle(.secondary)
                    }
                    if let r = result, let def = vm.course.item(r) {
                        VStack(spacing: 4) {
                            Text(def.icon).font(.system(size: 44))
                            Text(def.name).bold()
                            if let b = vm.banner { Text(b.text).font(PlayStyle.small) }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(12)
                        .background(PlayStyle.gold.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
    }

    /// 台の写真（高さ 70pt。左右の矢印で順番を入れかえる）
    private func tablePhoto(_ id: String, index i: Int) -> some View {
        Group {
            if let image = vm.photoImage(id) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color(.systemGray4).overlay { Text("🖼️") }
            }
        }
        .frame(width: 70, height: 70)
        .clipped()
        .contextMenu {
            if i > 0 { Button("左へ") { table.swapAt(i, i - 1) } }
            if i + 1 < table.count { Button("右へ") { table.swapAt(i, i + 1) } }
            Button("台から外す") { table.remove(at: i) }
        }
        .accessibilityLabel("台の写真 \(i + 1) 枚目")
    }

    private func combine() {
        let before = Set(vm.state.inventory)
        let items = table.filter { !isPhoto($0) }
        let photos = table.filter(isPhoto)
        if vm.combine(items, photos: photos) {
            result = vm.state.inventory.first { !before.contains($0) }
            table = []
            nothing = false
        } else {
            nothing = true
        }
    }
}

// MARK: - 一時停止（画面16）

struct PauseSheet: View {
    var vm: PlayViewModel
    var onQuit: () -> Void
    @State private var confirmRestart = false

    var body: some View {
        VStack(spacing: 12) {
            Text("一時停止中").font(PlayStyle.title).padding(.top, 8)
            Button("再開") { vm.resume() }.buttonStyle(PrimaryButtonStyle())
            if !vm.isTrial {
                Button("位置を合わせ直す") { vm.realign() }.buttonStyle(PrimaryButtonStyle(color: .gray))
            }
            Button("最初からやり直す") { confirmRestart = true }
                .buttonStyle(TextButtonStyle(color: PlayStyle.redText))
            Button("やめる") {
                vm.sheet = nil
                onQuit()
            }
            .buttonStyle(TextButtonStyle())
            Spacer()
        }
        .padding(20)
        .confirmationDialog("最初からにすると、今までの記録は消えます。いい？", isPresented: $confirmRestart, titleVisibility: .visible) {
            Button("最初からやり直す", role: .destructive) { vm.restart() }
            Button("やめる", role: .cancel) {}
        }
    }
}

/// ブラックライトで光る見えないインク：紫に光り、にじむ。浮かぶときに、ふわっと明るくなる
struct UVInk: ViewModifier {
    static let ink = Color(red: 0.82, green: 0.62, blue: 1)
    var on: Bool
    @State private var shown = false

    func body(content: Content) -> some View {
        if on {
            content
                .foregroundStyle(Self.ink)
                .shadow(color: Color(red: 0.69, green: 0.38, blue: 1), radius: shown ? 6 : 14)
                .shadow(color: Color(red: 0.69, green: 0.38, blue: 1).opacity(0.6), radius: 2)
                .opacity(shown ? 1 : 0.15)
                .onAppear { withAnimation(.easeOut(duration: 1.4)) { shown = true } }
        } else {
            content
        }
    }
}

// MARK: - メモを読む

/// 拾ったメモ。紙に書いた文を大きく読む（持ち物の中にも入っている）
struct NoteSheet: View {
    var vm: PlayViewModel
    var itemID: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("📝 メモを拾った").font(PlayStyle.title)
                Spacer()
                SheetCloseButton { vm.sheet = nil }
            }
            Text(vm.course.item(itemID)?.text ?? "")
                .font(MapPaper.font(.title3))
                .lineSpacing(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background { MapFrame() }
            Text("持ち物（🎒）から、いつでも読み直せるよ").font(PlayStyle.small).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(20)
    }
}
