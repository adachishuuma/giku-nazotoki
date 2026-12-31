import NazoCore
import SwiftUI

extension PuzzleKind {
    var label: String {
        switch self {
        case .pictures: "絵と ますの暗号"
        case .shift: "すりかえられた ことば"
        case .address: "ことばの 住所"
        case .rooms: "文字の 部屋"
        case .arrows: "冒険の きろく"
        case .maze: "うそつきの 迷路"
        case .tanuki: "たぬきの手紙"
        case .sudoku: "数独"
        case .spiral: "かたつむりの なぞ"
        case .numbers: "番号の ふだ"
        case .shiritori: "ちらばった 絵ふだ"
        case .leftover: "のこりものの ことば"
        case .flick: "ゆびさきの 呪文"
        case .fraction: "26ぶんの ことば"
        case .missing: "いない だれか"
        case .chests: "3つの 宝箱"
        case .dice: "海賊の サイコロ"
        case .clock: "とまった 時間"
        case .zodiac: "動物たちの 行列"
        case .strokes: "ふでの あと"
        case .safe: "3けたの 金庫"
        case .jukugo: "まんなかの 漢字"
        case .kanjiSum: "石にきざまれた 計算"
        case .kanjiSplit: "われた 漢字"
        case .sequences: "きえた 文字"
        case .letter: "とどいた 手紙"
        case .rule: "ひらめき謎（ルール探し）"
        }
    }

    var about: String {
        switch self {
        case .pictures: "絵の名前から 1文字ずつ拾う"
        case .shift: "五十音で ずらした文字を もどす"
        case .address: "数字が 五十音表の場所を 表す"
        case .rooms: "かべの形が 文字を表す"
        case .arrows: "矢印の通りに ますを進む"
        case .maze: "正しい道の文字だけを 読む"
        case .tanuki: "「た」を ぬいて読む"
        case .sudoku: "見せる数字を 自分で決められる"
        case .spiral: "うずまきに 読む。なぞなぞも 書ける"
        case .numbers: "絵の名前から、番号の文字を 見つける"
        case .shiritori: "絵を しりとりの順に ならべる"
        case .leftover: "絵の名前を 消して、のこりを読む"
        case .flick: "スマホの フリックで 文字を表す"
        case .fraction: "アルファベットの番号を ローマ字で読む"
        case .missing: "五十音の行から、いない文字を 読む"
        case .chests: "ほんとうの箱は 1つだけ。宝は どこ？"
        case .dice: "サイコロの うらの数を 読む"
        case .clock: "12で ひと回りする 時計のたし算"
        case .zodiac: "えとの 順番を たす"
        case .strokes: "ひらがなの 画数を 数える"
        case .safe: "◎と○を 手がかりに 3つの数字を当てる"
        case .jukugo: "まわりの漢字と 熟語になる漢字を 見つける"
        case .kanjiSum: "漢字を くっつけたり はがしたり する"
        case .kanjiSplit: "漢字の中の カタカナを 読む"
        case .sequences: "曜日・ドレミ・えとなどの、きえた文字を 見つける"
        case .letter: "「て が み」のように 文字を 読みかえる"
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
        case .spiral: "tornado"
        case .numbers: "list.number"
        case .shiritori: "link"
        case .leftover: "eraser.fill"
        case .flick: "hand.draw.fill"
        case .fraction: "character"
        case .missing: "person.fill.questionmark"
        case .chests: "shippingbox.fill"
        case .dice: "dice.fill"
        case .clock: "clock.fill"
        case .zodiac: "pawprint.fill"
        case .strokes: "paintbrush.pointed.fill"
        case .safe: "lock.fill"
        case .jukugo: "plus.viewfinder"
        case .kanjiSum: "plus.forwardslash.minus"
        case .kanjiSplit: "scissors"
        case .sequences: "calendar"
        case .letter: "envelope.open.fill"
        case .rule: "lightbulb.max.fill"
        }
    }

    /// 作る画面の分け方（できた謎の一覧と同じ）
    static func makers(_ genre: PuzzleCard.Genre) -> [PuzzleKind] {
        switch genre {
        case .insight: [.spiral, .numbers, .shiritori, .leftover, .kanjiSum, .kanjiSplit, .jukugo, .sequences, .pictures, .dice, .clock, .zodiac, .strokes, .rule]
        case .cipher: [.arrows, .rooms, .flick, .shift, .address, .letter, .fraction, .missing, .tanuki]
        case .logic: [.maze, .sudoku, .chests, .safe]
        }
    }

    /// 答えの欄の説明
    var answerNote: String? {
        switch self {
        case .sudoku: "①②…の ますの数字が答えになります。ひらがなの答えなら、数字を文字にかえる表も付きます。"
        case .spiral, .numbers, .flick, .fraction, .missing, .rooms, .maze, .pictures, .shift, .address, .tanuki: "8文字まで。"
        case .sequences: "8文字まで。使える文字：\(PuzzleMaker.sequenceLetters.joined())"
        case .jukugo, .kanjiSum, .kanjiSplit, .letter: "8文字まで。答えによっては、下の欄も 書いてね。"
        case .arrows: "2〜8文字。"
        case .shiritori: "2〜6文字。"
        case .leftover: "2〜5文字。"
        case .chests: "6文字まで。答えが 宝の入っている箱の名前になり、にせものの箱 2つは アプリが えらびます。"
        case .dice: "1〜6 だけを使った、5けたまでの数字。"
        case .clock: "1〜12 の数字。"
        case .zodiac: "5〜23 の数字。"
        case .strokes: "3〜16 の数字。"
        case .safe: "ちがう数字を 3つ（例：725）。"
        case .rule: nil
        }
    }
}

/// 「暗号の紙」の欄から開くシート（えらぶ・作る／直す）
@MainActor @Observable
final class PuzzleSheetHost {
    struct Request: Identifiable {
        enum Content {
            /// 今の正解を、作るときの はじめの答えにする
            case pick(answer: String, required: Character?)
            case edit(PuzzleRecipe, note: String, required: Character?)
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
                case .pick(let answer, let required):
                    PuzzlePicker(answer: answer, required: required, onUse: r.onUse)
                case .edit(let recipe, let note, let required):
                    NavigationStack {
                        PuzzleBuilder(recipe: recipe, note: note, required: required, onUse: r.onUse)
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
    /// 答えに入れないといけない文字（ヒントの言葉を先に決めたターンだけ）。入っていない紙はすすめない
    var required: Character?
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
                        Label("この紙の答えは「\(p.recipe.answer)」。この謎の答え「\(current)」に合う紙に かえよう", systemImage: "arrow.triangle.2.circlepath")
                            .font(.footnote.bold()).foregroundStyle(PlayStyle.goldText)
                        // 答えのほうを紙に合わせるのは、ヒントの言葉がくずれないときだけ
                        if required.map({ Answers.letters(of: p.recipe.answer).contains($0) }) ?? true {
                            Button("答えのほうを「\(p.recipe.answer)」にする") { answers = [p.recipe.answer] }
                                .buttonStyle(.borderless)
                        }
                    }
                }
                if let turn, turn.clue == nil, turn.join.picks.contains(where: { $0.question == questionID }), !Answers.joinMatchesOfficial(turn) {
                    Label("答えが変わったので、\(turn.title)（小問のまとまり）の合言葉も 作り直してね", systemImage: "link")
                        .font(.footnote.bold()).foregroundStyle(PlayStyle.redText)
                }
                if p.recipe.kind != .rule || p.recipe.examples != nil {
                    Button {
                        sheets.request = .init(content: .edit(p.recipe, note: p.recipe.kind == .rule ? hints.last ?? "" : "", required: required), onUse: use)
                    } label: { Label("この紙を直す", systemImage: "slider.horizontal.3") }
                }
            }
            // 答えが決まっていれば、その答えで作れる紙をすすめる
            if prompt.puzzle.map({ !$0.matches(answers) }) ?? true {
                ForEach(PuzzleMaker.ideas(for: current).prefix(3), id: \.kind) { r in
                    Button { sheets.request = .init(content: .edit(r, note: "", required: required), onUse: use) } label: { PaperRow(kind: r.kind) }
                }
            }
            Button { sheets.request = .init(content: .pick(answer: current, required: required), onUse: use) } label: {
                Label(prompt.puzzle == nil ? "ほかの紙も見る" : "ほかの紙に かえる", systemImage: "scroll.fill")
            }
            if prompt.puzzle != nil {
                Button("紙をはずす", role: .destructive) { prompt.puzzle = nil }
            }
        } header: {
            Text(current.isEmpty || prompt.puzzle?.matches(answers) == true ? "暗号の紙（なくてもよい）" : "答え「\(current)」で作れる 暗号の紙")
        } footer: {
            if prompt.puzzle == nil { Text("暗号の紙＝絵や記号を解くと、答えが出てくる紙。タップすると見本が見られます。使うと、問題の文とヒントも自動で入ります。") }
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
    var required: Character?
    var onUse: (PuzzleDraft) -> Void
    @Environment(\.dismiss) private var dismiss
    /// 答えが決まっていれば、その答えで作れる紙から見せる
    @State private var making: Bool?

    var body: some View {
        NavigationStack {
            List {
                let making = making ?? !answer.isEmpty
                Section {
                    Text("暗号の紙＝絵や記号を解くと、答えが出てくる紙。")
                        + Text(answer.isEmpty ? "" : "この謎の答えは「\(answer)」です。").bold()
                        + Text(required.map { "答えには「\(String($0))」が必要です。" } ?? "")
                }
                .font(.footnote)
                Picker("えらび方", selection: Binding(get: { making }, set: { self.making = $0 })) {
                    Text("答えから作る").tag(true)
                    Text("できた謎を使う").tag(false)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                if making { makers } else { ready }
            }
            .navigationTitle("暗号の紙")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("やめる") { dismiss() } } }
        }
    }

    /// 作り方の一覧。答えが文字の紙と、数字の紙を分ける
    @ViewBuilder
    private var makers: some View {
        let ideas = PuzzleMaker.ideas(for: answer)
        let used = Set(ideas.map(\.kind))
        let rest = PuzzleCard.Genre.allCases.flatMap { PuzzleKind.makers($0) }.filter { !used.contains($0) && $0 != .rule }
        if !ideas.isEmpty {
            Section {
                ForEach(ideas, id: \.kind) { makerRow($0) }
            } header: { Text("答え「\(answer)」で作れる紙") } footer: { Text("タップすると、できあがりの見本が見られます。") }
        }
        let letters = rest.filter { !$0.isNumeric }
        if !letters.isEmpty {
            Section(answer.isEmpty ? "答えが 文字の紙" : "答えが 文字の紙（答えを変えるか、書き足すと作れる）") {
                ForEach(letters, id: \.self) { makerRow(blank($0)) }
            }
        }
        let numbers = rest.filter(\.isNumeric)
        // 答えに入れる文字が決まっている小問では、数字の答えは使えない
        if required == nil, !numbers.isEmpty {
            Section(answer.isEmpty ? "答えが 数字の紙" : "答えが 数字の紙（答えを数字に変えると作れる）") {
                ForEach(numbers, id: \.self) { makerRow(blank($0)) }
            }
        }
        Section("自分でルールを考える") { makerRow(blank(.rule)) }
    }

    /// 答えも決まっている謎の一覧。答えが文字の謎と、数字の謎を分ける
    @ViewBuilder
    private var ready: some View {
        let cards = PuzzleLibrary.cards.filter { c in required.map { Answers.letters(of: c.draft.answer).contains($0) } ?? true }
        let numbers = cards.filter { $0.draft.answer.allSatisfy(\.isNumber) }
        let letters = cards.filter { !$0.draft.answer.allSatisfy(\.isNumber) }
        if cards.isEmpty {
            Section { Text("「\(required.map(String.init) ?? "")」が入った答えの謎は、ありません。「答えから作る」を使ってね。").foregroundStyle(.secondary) }
        }
        if !letters.isEmpty { Section("答えが 文字の謎") { ForEach(letters, content: cardRow) } }
        if !numbers.isEmpty { Section("答えが 数字の謎") { ForEach(numbers, content: cardRow) } }
        if !cards.isEmpty {
            Section {} footer: { Text("答えも決まっている謎です。えらぶと、この謎の答えは その謎の答えに 変わります。★が多いほど むずかしい謎です。") }
        }
    }

    private func cardRow(_ card: PuzzleCard) -> some View {
        NavigationLink { PuzzleCardPage(card: card, answer: answer, required: required, onUse: onUse) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.title)
                    Text(card.genre.label).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(String(repeating: "★", count: card.level)).foregroundStyle(PlayStyle.goldText)
                    .accessibilityLabel("むずかしさ \(card.level)")
            }
        }
    }

    /// まだ作れない紙の、作り始めの形
    private func blank(_ kind: PuzzleKind) -> PuzzleRecipe {
        let fits = kind.isNumeric == (!answer.isEmpty && answer.allSatisfy(\.isNumber))
        return PuzzleRecipe(kind, answer: fits ? answer : "", seed: Int.random(in: 1...9999), size: kind == .sudoku ? 4 : kind == .maze ? 6 : nil)
    }

    private func makerRow(_ recipe: PuzzleRecipe) -> some View {
        NavigationLink { PuzzleBuilder(recipe: recipe, required: required, onUse: onUse) } label: { PaperRow(kind: recipe.kind) }
    }
}

/// 紙の作り方 1 つの行
private struct PaperRow: View {
    var kind: PuzzleKind

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: kind.icon).foregroundStyle(PlayStyle.goldText).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.label).foregroundStyle(Color.primary)
                Text(kind.about).font(.caption).foregroundStyle(Color.secondary)
            }
        }
    }
}

/// できた謎 1 つを見て決める
private struct PuzzleCardPage: View {
    var card: PuzzleCard
    /// 今の正解（「答えを変える」の、はじめの答え）
    var answer: String
    var required: Character?
    var onUse: (PuzzleDraft) -> Void
    @State private var open = false

    var body: some View {
        List {
            PaperPreview(puzzle: card.draft.puzzle, text: card.draft.text)
            Section {
                if let recipe = card.remake(current: answer) {
                    NavigationLink { PuzzleBuilder(recipe: recipe, sample: true, required: required, onUse: onUse) } label: {
                        Label("答えを変える", systemImage: "pencil.and.scribble")
                    }
                }
            } footer: {
                Text(card.remake(current: answer) == nil ? "この謎は 答えと図が ぴったり組になっているので、答えは変えられません。"
                     : "同じしくみで、入れた答えの謎を 作ります。")
            }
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
    /// はじめに入っている なぞなぞの文などが見本のとき true。答えを変えたら、合わなくなるので消す
    @State var sample = false
    var required: Character?
    var onUse: (PuzzleDraft) -> Void
    @State private var draft: PuzzleDraft?
    @State private var problem = ""

    var body: some View {
        Form {
            if recipe.kind == .rule { ruleFields }
            Section {
                TextField(recipe.kind == .sudoku ? "答え（ひらがな か 数字）" : recipe.kind.isNumeric ? "答え（数字）" : "答え（ひらがな）", text: $recipe.answer)
                    .keyboardType(recipe.kind.isNumeric ? .numberPad : .default)
                if recipe.kind == .sudoku || recipe.kind == .maze {
                    Picker("大きさ", selection: Binding(get: { recipe.size ?? 4 }, set: { recipe.size = $0; recipe.open = nil })) {
                        ForEach(recipe.kind == .sudoku ? Sudoku.sizes : [6, 7, 8], id: \.self) { Text("\($0)×\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                // うずまきは答えだけで形が決まる
                if recipe.kind != .rule, recipe.kind != .spiral {
                    Button { recipe.open = nil; recipe.seed = Int.random(in: 1...9999) } label: {
                        Label("別の紙にする", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
            } header: {
                Text("答え")
            } footer: {
                if lacksLetter, let required {
                    Text("この謎の答えには「\(String(required))」が必要です（ヒントの言葉を作るため）。").foregroundStyle(PlayStyle.redText)
                } else if let note = recipe.kind.answerNote { Text(note) }
            }
            if recipe.kind == .spiral {
                Section {
                    TextField("例：うみにいるほしは", text: Binding(get: { recipe.ask ?? "" }, set: { recipe.ask = $0.isEmpty ? nil : $0 }))
                } header: { Text("なぞなぞの文（なくてもよい）") } footer: {
                    Text("書くと、うずまきが なぞなぞになります（24文字まで）。書かないと「こたえは○○」と 読める紙になります。")
                }
            }
            if recipe.kind.mayNeedInput { inputFields }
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
            UseButton(enabled: draft != nil && !lacksLetter) {
                guard var d = draft else { return }
                let rule = note.trimmingCharacters(in: .whitespacesAndNewlines)
                if recipe.kind == .rule, !rule.isEmpty, !d.hints.contains(rule) { d.hints.append(rule) }
                onUse(d)
            }
        }
        .onChange(of: recipe.answer) {
            if sample { sample = false; recipe.ask = nil }
        }
        .onChange(of: recipe, initial: true) {
            do throws(PuzzleError) { draft = try PuzzleMaker.make(recipe) } catch { draft = nil; problem = error.message }
        }
    }

    /// 必要な文字が、答えに入っていない
    private var lacksLetter: Bool { required.map { !Answers.letters(of: recipe.answer).contains($0) } ?? false }

    private func ask(clearing: Bool = false) -> Binding<String> {
        Binding(get: { recipe.ask ?? "" }, set: { new in
            guard new != recipe.ask ?? "" else { return }
            recipe.ask = new.isEmpty ? nil : new
            sample = false
            if clearing { recipe.examples = nil }
        })
    }

    /// 漢字や文を、作る人が書き足す欄。書かなければ、アプリが知っているものを使う
    @ViewBuilder
    private var inputFields: some View {
        switch recipe.kind {
        case .jukugo:
            let list = PuzzleMaker.compass(recipe)
            Section {
                TextField(list.isEmpty ? "例：花火" : list.map(\.center).joined(), text: ask(clearing: true)).accessibilityLabel("まんなかの漢字")
            } header: { Text("まんなかの漢字（答えを漢字で）") } footer: {
                Text("「はなび」や「ほうせき」など、アプリが知っている答えなら 書かなくても 作れます。")
            }
            ForEach(list.indices, id: \.self) { i in
                Section {
                    around(list, i, 0, "上　□＋\(list[i].center)")
                    around(list, i, 1, "左　□＋\(list[i].center)")
                    around(list, i, 2, "右　\(list[i].center)＋□")
                    around(list, i, 3, "下　\(list[i].center)＋□")
                } header: { Text("「\(list[i].center)」と 2文字の熟語になる漢字") } footer: {
                    if i == list.count - 1 { Text("□に入る漢字を 1文字ずつ。3つ以上 入れてね。") }
                }
            }
        case .kanjiSum:
            Section {
                TextField("例：日＋生", text: ask())
            } header: { Text("漢字の式") } footer: {
                Text("「ほし」や「いわ」など、アプリが知っている答えなら 書かなくても 作れます。「時－寺＋生」のように ひき算も 使えます。")
            }
        case .kanjiSplit:
            Section {
                TextField("例：公", text: ask())
            } header: { Text("われる漢字") } footer: {
                Text("わけると カタカナの答えになる漢字（公 ＝ ハ ＋ ム）。アプリが知っている漢字で作れる答えなら 書かなくても だいじょうぶ。")
            }
        case .letter:
            Section {
                TextField("例：みなみの ぎゃくは、どっち？", text: ask(), axis: .vertical)
            } header: { Text("なぞなぞの文") } footer: {
                Text("答えが上の答えになる文を、ひらがなで 書いてね。「み」を「て」に かえるなど、アプリが 暗号にします。書かないと「あんごうは ○○」を 暗号にします。")
            }
        default:
            EmptyView()
        }
    }

    private func around(_ list: [PuzzleMaker.Compass], _ i: Int, _ k: Int, _ label: String) -> some View {
        LabeledContent(label) {
            TextField("なし", text: Binding(get: { list[i].around[k] }, set: { new in
                // 欄を出入りしただけのときは、自動のままにする
                guard new != list[i].around[k] else { return }
                var all = list
                all[i].around[k] = new
                recipe.examples = PuzzleMaker.compassExamples(all)
            }))
            .multilineTextAlignment(.trailing)
            .accessibilityLabel(label)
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
/// 自分で作るルールの紙（rule）と、なぞなぞの文や漢字を書き足した紙（ask）は、書いたものが答えに結びついているので作り直さない（「この紙を直す」で直す）。
struct FollowAnswer: ViewModifier {
    @Binding var prompt: Prompt
    @Binding var answers: [String]
    @Binding var hints: [String]

    func body(content: Content) -> some View {
        content.task(id: answers) {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, let p = prompt.puzzle, !p.matches(answers), p.recipe.kind != .rule, p.recipe.ask == nil,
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
