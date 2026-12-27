import NazoCore
import SwiftUI

extension PuzzleKind {
    var label: String {
        switch self {
        case .pictures: "絵と ますの暗号"
        case .shift: "五十音ずらし"
        case .address: "五十音の住所"
        case .rooms: "文字の部屋（記号の暗号）"
        case .arrows: "矢印の冒険"
        case .maze: "文字の迷路"
        case .tanuki: "たぬきの手紙"
        case .sudoku: "数独"
        case .rule: "ひらめき謎（ルール探し）"
        }
    }

    var about: String {
        switch self {
        case .pictures: "絵の名前から 1文字ずつ拾う"
        case .shift: "例を見て、文字のずれに気づく"
        case .address: "数字が五十音表の場所だと気づく"
        case .rooms: "かべの形が文字を表す"
        case .arrows: "矢印の通りに ますを進む"
        case .maze: "正しい道の文字だけを読む"
        case .tanuki: "「た」を ぬいて読む"
        case .sudoku: "見せる数字を自分で決められる"
        case .rule: "例を自分で書いて、ルールを当てさせる"
        }
    }

    var icon: String {
        switch self {
        case .pictures: "photo.on.rectangle"
        case .shift: "textformat.abc"
        case .address: "number"
        case .rooms: "square.split.2x2"
        case .arrows: "arrow.triangle.turn.up.right.diamond"
        case .maze: "point.topleft.down.to.point.bottomright.curvepath"
        case .tanuki: "envelope.fill"
        case .sudoku: "squareshape.split.3x3"
        case .rule: "lightbulb.max.fill"
        }
    }
}

/// 「暗号の紙」の欄から開くシート（えらぶ・作る／直す）
@MainActor @Observable
final class PuzzleSheetHost {
    struct Request: Identifiable {
        enum Content {
            /// 今の正解を、作るときの はじめの答えにする
            case pick(answer: String)
            case edit(PuzzleRecipe, note: String)
        }
        let id = UUID()
        var content: Content
        var onUse: (PuzzleDraft) -> Void
    }

    var request: Request?
}

/// シートを Form の行に付けると、行が画面の外へ出たとき（キーボードを閉じて上の案内が戻ったときなど）に
/// シートごと作り直され、書きかけが消えて「できた謎から えらぶ」に戻る。そのため Form 全体に付ける。
private struct PuzzleSheets: ViewModifier {
    @State private var host = PuzzleSheetHost()

    func body(content: Content) -> some View {
        content
            .environment(host)
            .sheet(item: $host.request) { r in
                switch r.content {
                case .pick(let answer):
                    PuzzlePicker(answer: answer, onUse: r.onUse)
                case .edit(let recipe, let note):
                    NavigationStack {
                        PuzzleBuilder(recipe: recipe, note: note, onUse: r.onUse)
                            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("やめる") { host.request = nil } } }
                    }
                }
            }
    }
}

extension View {
    /// PuzzleSection を入れた Form に必ず付ける
    func puzzleSheets() -> some View { modifier(PuzzleSheets()) }
}

/// 問題に付ける「暗号の紙」の欄。小問・大謎のどの編集画面でも同じものを使う（Form に puzzleSheets() を付ける）
struct PuzzleSection: View {
    /// この謎が入っているターン（大謎なら nil）。答えが変わって合言葉がずれたら知らせる
    var turn: Turn?
    var questionID: String
    /// 手順の画面では、見出しと説明を出さない
    var compact = false
    @Binding var prompt: Prompt
    @Binding var answers: [String]
    @Binding var hints: [String]
    @Environment(PuzzleSheetHost.self) private var sheets

    var body: some View {
        Section {
            if let p = prompt.puzzle {
                PaperPreview(puzzle: p)
                if !p.matches(answers) {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("紙を解くと「\(p.recipe.answer)」。今の正解とちがいます", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.bold()).foregroundStyle(PlayStyle.redText)
                        Button("正解を「\(p.recipe.answer)」にもどす") { answers = [p.recipe.answer] }
                            .buttonStyle(.borderless)
                    }
                }
                if let turn, turn.join.picks.contains(where: { $0.question == questionID }), !Answers.joinMatchesOfficial(turn) {
                    Label("答えが変わったので、「\(turn.title)」の合言葉（つなぐ文字）も 直してね", systemImage: "link")
                        .font(.footnote.bold()).foregroundStyle(PlayStyle.redText)
                }
                if p.recipe.kind != .rule || p.recipe.examples != nil {
                    Button {
                        sheets.request = .init(content: .edit(p.recipe, note: p.recipe.kind == .rule ? hints.last ?? "" : ""), onUse: use)
                    } label: { Label("この紙を直す", systemImage: "slider.horizontal.3") }
                }
            }
            Button { sheets.request = .init(content: .pick(answer: current), onUse: use) } label: {
                Label(prompt.puzzle == nil ? (compact ? "暗号の紙を使う" : "暗号の紙を えらぶ・作る") : "ほかの紙に かえる", systemImage: "scroll.fill")
            }
            if prompt.puzzle != nil {
                Button("紙をはずす", role: .destructive) { prompt.puzzle = nil }
            }
        } header: {
            if !compact { Text("暗号の紙（なくてもよい）") }
        } footer: {
            if prompt.puzzle == nil, !compact { Text("紙を使うと、問題の文・正解・ヒントも その紙のものに入れかわります。あとで直せます。") }
            if prompt.puzzle != nil, !compact { Text("正解を変えると、紙もその答えに合わせて作り直します。") }
        }
        .modifier(FollowAnswer(prompt: $prompt, answers: $answers, hints: $hints))
    }

    private var current: String {
        answers.first { !CreationGuide.placeholderAnswers.contains($0) } ?? ""
    }

    private func use(_ d: PuzzleDraft) {
        prompt = Prompt(text: d.text, puzzle: d.puzzle)
        // 同じ答えなら、足してある別の書き方を残す
        if !d.puzzle.matches(answers) { answers = [d.answer] }
        hints = d.hints
        sheets.request = nil
    }
}

/// 遊ぶ人に見える形
struct PaperPreview: View {
    var puzzle: Puzzle
    var text = ""

    var body: some View {
        VStack(spacing: 12) {
            if !text.isEmpty { Text(text).font(MapPaper.font(.title3)).multilineTextAlignment(.center) }
            PuzzleView(puzzle: puzzle, side: 40)
        }
        .foregroundStyle(MapPaper.ink)
        .frame(maxWidth: .infinity)
        .padding(28)
        .background { MapPaper.base; MapFrame().padding(10) }
        .environment(\.colorScheme, .light)
        .listRowInsets(EdgeInsets())
    }
}

/// 謎をえらぶ・作る
private struct PuzzlePicker: View {
    /// 今の正解（作るときの、はじめの答え）
    var answer: String
    var onUse: (PuzzleDraft) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var making = false

    var body: some View {
        NavigationStack {
            List {
                Picker("えらび方", selection: $making) {
                    Text("できた謎から えらぶ").tag(false)
                    Text("自分で作る").tag(true)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                if making {
                    Section {
                        ForEach([PuzzleKind.sudoku, .rule], id: \.self, content: makerRow)
                    } header: { Text("じっくり作る") }
                    Section {
                        ForEach(PuzzleKind.allCases.filter { $0 != .sudoku && $0 != .rule }, id: \.self, content: makerRow)
                    } header: { Text("答えを入れるだけで できる") }
                } else {
                    ForEach(PuzzleCard.Genre.allCases, id: \.self) { g in
                        Section(g.label) {
                            ForEach(PuzzleLibrary.cards.filter { $0.genre == g }) { card in
                                NavigationLink { PuzzleCardPage(card: card, onUse: onUse) } label: {
                                    HStack {
                                        Text(card.title)
                                        Spacer()
                                        Text(String(repeating: "★", count: card.level)).foregroundStyle(PlayStyle.goldText)
                                            .accessibilityLabel("むずかしさ \(card.level)")
                                    }
                                    .frame(minHeight: 32)
                                }
                            }
                        }
                    }
                    if !answer.isEmpty {
                        Section {} footer: { Text("今の答え「\(answer)」のまま紙にしたいときは、「自分で作る」を えらんでね。") }
                    }
                }
            }
            .navigationTitle("暗号の紙")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("やめる") { dismiss() } } }
        }
    }

    private func makerRow(_ kind: PuzzleKind) -> some View {
        NavigationLink {
            PuzzleBuilder(recipe: PuzzleRecipe(kind, answer: answer, seed: Int.random(in: 1...9999),
                                               size: kind == .sudoku ? 4 : kind == .maze ? 6 : nil), onUse: onUse)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: kind.icon).foregroundStyle(PlayStyle.goldText).frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.label)
                    Text(kind.about).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// できた謎 1 つを見て決める
private struct PuzzleCardPage: View {
    var card: PuzzleCard
    var onUse: (PuzzleDraft) -> Void
    @State private var open = false

    var body: some View {
        List {
            PaperPreview(puzzle: card.draft.puzzle, text: card.draft.text)
            Section {
                DisclosureGroup("答えとヒントを見る", isExpanded: $open) {
                    LabeledContent("答え", value: card.draft.answer)
                    ForEach(Array(card.draft.hints.enumerated()), id: \.offset) { i, h in
                        Text("ヒント\(i + 1)：\(h)").font(.subheadline)
                    }
                }
            } footer: {
                Text("まず自分で解いてみよう！")
            }
        }
        .navigationTitle(card.title)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { UseButton { onUse(card.draft) } }
    }
}

private struct UseButton: View {
    var enabled = true
    var action: () -> Void

    var body: some View {
        Button("この謎を使う", action: action)
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!enabled)
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(.bar)
    }
}

/// 紙を作る：答えなどを変えると、すぐ下の見本が変わる
private struct PuzzleBuilder: View {
    @State var recipe: PuzzleRecipe
    /// rule の、ルールの説明（2 つ目のヒントになる）
    @State var note = ""
    var onUse: (PuzzleDraft) -> Void
    @State private var draft: PuzzleDraft?
    @State private var problem = ""

    var body: some View {
        Form {
            if recipe.kind == .rule { ruleFields }
            Section {
                TextField(recipe.kind == .sudoku ? "答え（ひらがな か 数字）" : "答え（ひらがな）", text: $recipe.answer)
                if recipe.kind == .sudoku || recipe.kind == .maze {
                    Picker("大きさ", selection: Binding(get: { recipe.size ?? 4 }, set: { recipe.size = $0; recipe.open = nil })) {
                        ForEach(recipe.kind == .sudoku ? Sudoku.sizes : [6, 7, 8], id: \.self) { Text("\($0)×\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                if recipe.kind != .rule {
                    Button { recipe.open = nil; recipe.seed = Int.random(in: 1...9999) } label: {
                        Label("別の紙にする", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
            } header: {
                Text("答え")
            } footer: {
                if recipe.kind == .sudoku { Text("①②…の ますの数字が答えになります。ひらがなの答えなら、数字を文字にかえる表も付きます。") }
            }
            if recipe.kind == .sudoku { SudokuFields(recipe: $recipe, draft: draft) }
            if let draft {
                Section("遊ぶ人に見える紙") { PaperPreview(puzzle: draft.puzzle, text: draft.text) }
            } else {
                Section { Label(problem, systemImage: "pencil.and.outline").foregroundStyle(.secondary) }
            }
        }
        .navigationTitle(recipe.kind.label)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            UseButton(enabled: draft != nil) {
                guard var d = draft else { return }
                let rule = note.trimmingCharacters(in: .whitespacesAndNewlines)
                if recipe.kind == .rule, !rule.isEmpty, !d.hints.contains(rule) { d.hints.append(rule) }
                onUse(d)
            }
        }
        .onChange(of: recipe, initial: true) {
            do throws(PuzzleError) { draft = try PuzzleMaker.make(recipe) } catch { draft = nil; problem = error.message }
        }
    }

    @ViewBuilder
    private var ruleFields: some View {
        let count = max(3, recipe.examples?.count ?? 0)
        Section {
            ForEach(0..<count, id: \.self) { i in
                HStack {
                    TextField(["りす", "いか", "わに"][i % 3], text: example(i, \.left)).accessibilityLabel("例\(i + 1)の左")
                    Text("→")
                    TextField(["すり", "かい", "にわ"][i % 3], text: example(i, \.right)).accessibilityLabel("例\(i + 1)の右")
                }
            }
            if count < 6 {
                Button { fill(count + 1) } label: { Label("例を足す", systemImage: "plus") }
            }
        } header: {
            Text("例（左 → 右）")
        } footer: {
            Text("同じルールで変わる例を 2つ以上。絵文字も使えます。うすい字は「さかさことば」の見本です。")
        }
        Section {
            TextField("いるか", text: Binding(get: { recipe.ask ?? "" }, set: { recipe.ask = $0 })).accessibilityLabel("さいごに聞くこと")
        } header: { Text("さいごに聞くこと（→ ？）") }
        Section {
            TextField("例：うしろから読む", text: $note, axis: .vertical)
        } header: { Text("どんなルール？（さいごのヒントになる）") }
    }

    private func fill(_ n: Int) {
        var list = recipe.examples ?? []
        while list.count < n { list.append(PuzzleExample("", "")) }
        recipe.examples = list
    }

    private func example(_ i: Int, _ key: WritableKeyPath<PuzzleExample, String>) -> Binding<String> {
        Binding(get: { recipe.examples?.indices.contains(i) == true ? recipe.examples![i][keyPath: key] : "" },
                set: { v in fill(i + 1); recipe.examples![i][keyPath: key] = v })
    }
}

/// 数独の見せる数字を、ますをタップして自分で決める
private struct SudokuFields: View {
    @Binding var recipe: PuzzleRecipe
    var draft: PuzzleDraft?
    @State private var base: Sudoku.Base?

    var body: some View {
        Section {
            Toggle("見せる数字を 自分で決める", isOn: Binding(
                get: { recipe.open != nil },
                set: { recipe.open = $0 ? draft.map { Sudoku.openCells(of: $0.puzzle) } ?? [] : nil }
            ))
            .disabled(recipe.open == nil && draft == nil)
            if let open = recipe.open, let base {
                let shown = Set(open)
                VStack(spacing: 10) {
                    editor(base, shown)
                    if base.isUnique(open: shown) {
                        Label("数字 \(shown.count)こ。答えは 1つに決まるよ", systemImage: "checkmark.seal.fill").foregroundStyle(PlayStyle.greenText)
                    } else {
                        Label("数字が足りなくて、答えが 1つに決まらない", systemImage: "exclamationmark.triangle.fill").foregroundStyle(PlayStyle.redText)
                    }
                }
                .font(.footnote.bold())
                .frame(maxWidth: .infinity)
            }
        } header: {
            Text("見せる数字")
        } footer: {
            if recipe.open != nil { Text("ますをタップすると、見せる・かくすが 切りかわります。へらすほど むずかしくなるよ。") }
        }
        .onChange(of: [recipe.answer, "\(recipe.seed)", "\(recipe.size ?? 4)"], initial: true) { old, new in
            base = try? Sudoku.base(recipe)
            // 答えを変えると数字の並びも変わるので、えらんだますは使えない
            if old != new, recipe.open != nil { recipe.open = nil }
        }
    }

    private func editor(_ base: Sudoku.Base, _ shown: Set<Int>) -> some View {
        let n = base.size
        return SquareGrid(cols: n, side: 48) {
            ForEach(0..<n * n, id: \.self) { i in
                let on = shown.contains(i), marked = base.marked.contains(i)
                Button {
                    recipe.open = (on ? shown.subtracting([i]) : shown.union([i])).sorted()
                } label: {
                    (marked ? PlayStyle.gold.opacity(0.5) : on ? PlayStyle.blue.opacity(0.15) : .clear)
                        .overlay {
                            Text(String(base.full[i]))
                                .font(.system(size: 20, weight: on ? .bold : .regular))
                                .foregroundStyle(on ? Color.primary : Color.secondary.opacity(0.45))
                        }
                        .border(Color.secondary.opacity(0.5), width: 0.5)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .disabled(marked)
                .accessibilityLabel("\(i / n + 1)行 \(i % n + 1)列 \(base.full[i])")
                .accessibilityValue(marked ? "答えのます" : on ? "見せる" : "かくす")
            }
        }
        .border(Color.primary, width: 2)
    }
}

/// 正解を変えたら、暗号の紙もその答えに合わせて作り直す。
/// 打っている途中で何度も作らないよう、少し待ってから作る。
/// 問題の文とヒントは、紙が作ったままのときだけ入れかえる（自分で書きかえた文は残す）。
/// 自分で作るルールの紙（rule）は、例が答えに結びついているので作り直さない（「この紙を直す」で直す）。
struct FollowAnswer: ViewModifier {
    @Binding var prompt: Prompt
    @Binding var answers: [String]
    @Binding var hints: [String]

    func body(content: Content) -> some View {
        content.task(id: answers) {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, let p = prompt.puzzle, !p.matches(answers), p.recipe.kind != .rule,
                  let answer = answers.first?.trimmingCharacters(in: .whitespaces), !answer.isEmpty,
                  !CreationGuide.placeholderAnswers.contains(answer) else { return }
            var recipe = p.recipe
            recipe.answer = answer
            // この答えでは作れない紙（数独に合わない・長すぎるなど）なら、そのままにして警告を出す
            guard let draft = try? PuzzleMaker.make(recipe) else { return }
            let old = try? PuzzleMaker.make(p.recipe)
            var next = prompt
            next.puzzle = draft.puzzle
            if old == nil || prompt.text == old?.text || prompt.text.isEmpty { next.text = draft.text }
            prompt = next
            if old == nil || hints == old?.hints || hints.isEmpty { hints = draft.hints }
        }
    }
}
