import NazoCore
import SwiftUI

// MARK: - 全体を見る

/// 全体の行 1 つ。小問なら、考えるページと置くページをまとめる
struct MapNode: Identifiable {
    let id: String
    let label: String
    let icon: String
    /// ターンの名前（ターンの中の行だけ）
    let group: String?
    let pages: [WizardPage]
    var done = false
}

/// コース全体の一覧。終わった所と今の所はタップで行ける
struct CourseMapSheet: View {
    var nodes: [MapNode]
    var current: WizardPage
    var reachableIndex: Int
    var pages: [WizardPage]
    var go: (WizardPage) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups, id: \.first!.id) { g in
                    if let name = g[0].group { Section(name) { ForEach(g) { row($0) } } } else { Section { ForEach(g) { row($0) } } }
                }
            }
            .navigationTitle("全体")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("閉じる") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }

    /// 同じターンの行をまとめる
    private var groups: [[MapNode]] {
        nodes.reduce(into: []) { list, n in
            if let last = list.last?.last, last.group == n.group { list[list.count - 1].append(n) } else { list.append([n]) }
        }
    }

    private func row(_ n: MapNode) -> some View {
        let here = n.pages.contains(current)
        let first = n.pages.compactMap { pages.firstIndex(of: $0) }.min() ?? 0
        return Button {
            // 途中の謎なら、まだの所から
            go(here ? current : n.pages.first { pages.firstIndex(of: $0) == reachableIndex } ?? n.pages[0])
        } label: {
            HStack(spacing: 12) {
                Image(systemName: n.icon).foregroundStyle(PlayStyle.goldText).frame(width: 28)
                Text(n.label).fontWeight(here ? .bold : .regular).foregroundStyle(.primary)
                Spacer()
                if here { Text("いまここ").font(.caption.bold()).foregroundStyle(PlayStyle.goldText) }
                if n.done { Image(systemName: "checkmark.circle.fill").foregroundStyle(PlayStyle.green).accessibilityLabel("できた") }
            }
        }
        .disabled(first > reachableIndex && !here)
        .opacity(first > reachableIndex && !here ? 0.4 : 1)
    }
}

// MARK: - 説明

/// ページごとの「この画面でやること」。ここだけ読んで分かるように、専門の言葉には必ず意味を付ける
@MainActor
enum PageHelp {
    static func guide(_ page: WizardPage, _ c: Course) -> PageGuide {
        func answer(_ q: Question?) -> String? { q?.answers.first.flatMap { CreationGuide.placeholderAnswers.contains($0) ? nil : $0 } }
        func step(_ s: QuestionStep, _ q: Question?, finale: Bool) -> PageGuide {
            let name = finale ? "大謎（最後の謎。解くと脱出成功）" : "小問（部屋に置く謎カード 1枚）"
            switch s {
            case .answer:
                if let q, let ch = c.requiredLetter(for: q.id), let word = c.turn(containing: q.id)?.clue {
                    return PageGuide(what: "\(name)の答えを決めます。答えのどこかに「\(ch)」を入れてね。小問の答えから 1文字ずつ集めると「\(word)」になるようにするためです。",
                                     example: PuzzleMaker.answerWords(containing: ch, limit: 1).first.map { "「\($0.name)」なら「\(ch)」が入っている" })
                }
                return PageGuide(what: "\(name)の答えを、問題より先に決めます。答えが決まると、次の画面で、その答えになる謎を すすめます。", example: finale ? "たからばこ" : "きぼう")
            case .prompt:
                return PageGuide(what: "\(answer(q).map { "解くと「\($0)」になる問題" } ?? "問題")を作ります。文を自分で書くか、下の「暗号の紙」（絵や記号を解くと答えが出る、できあがった謎）から えらぼう。",
                                 example: "答えが「きぼう」なら「絶望の反対は？」")
            case .gimmick:
                return PageGuide(what: "この謎は、部屋で何かをすると答えが出てきます。「何をしたら」「何が起きるか」を決めます。", example: "壁を見つめたら、文字が出る")
            case .extras:
                return PageGuide(what: "謎カードが、部屋にどう現れるかを えらびます。迷ったら「そのまま」でOK。えらばなくても次へ進めます。", example: "「宝箱」なら、宝箱をタップすると謎が出る")
            }
        }
        switch page {
        case .intro:
            return PageGuide(what: "謎解きの作り方を えらびます。はじめてなら、謎がもう入っている「宝さがし」がおすすめ。")
        case .title:
            return PageGuide(what: "これから作る謎解きに、名前をつけます。遊ぶ人が、一覧でえらぶときに見ます。", example: "消えた宝箱の鍵")
        case .story:
            return PageGuide(what: "遊ぶ人が、始める前に読む物語を書きます。何が起きて、何をすれば脱出できるのかを短く。", example: "おじいちゃんが宝箱の鍵をかくした。謎を解いて見つけよう！")
        case .question(let id, let s):
            return step(s, c.question(id), finale: false)
        case .finale(let s):
            return step(s, c.finale.asQuestion, finale: true)
        case .place:
            return PageGuide(what: "できた謎カードを部屋に置きます。置きたい所にスマホを近づけて「ここに置く」をおそう。", example: "机の上・本棚の 2段目・ドアの横の壁")
        case .keyPlace:
            return PageGuide(what: "宝箱を開けるカギを部屋に隠します。遊ぶ人は、カギを見つけてタップすると拾えます。", example: "本棚のすき間・ソファの下")
        case .turnWord(let id):
            let title = c.turn(id)?.title ?? "ターン"
            return PageGuide(what: "\(title)は、小問（謎カード）をいくつかまとめた 1区切り。ゲームの「ステージ」と同じです。小問の答えから 1文字ずつ集めると出てくる言葉を、先に決めます。遊ぶ人に、次に何をするかを教える言葉がおすすめ。")
        case .turnAnswer(let id):
            let word = c.turn(id)?.clue ?? ""
            return PageGuide(what: "小問を全部解いた人が見つける、\(c.turn(id)?.title ?? "ターン")（小問のまとまり）の答えを決めます。「\(word)」はヒント。そのとおりにしたら見つかるものを、答えにします。これを入れると、次へ進めます。",
                             example: "「つなげろ」→ 謎の光を線でつなぐ → 「N」の形になる → 答えは「N」")
        case .memoPlace:
            return PageGuide(what: "手がかりのメモを部屋に置きます。遊ぶ人は、タップすると拾えて、いつでも読めます。", example: "机の引き出しの前・時計の横")
        case .propPlace:
            return PageGuide(what: "時間で姿が変わる物を部屋に置きます。遊ぶ人が時計で部屋の時間を変えると、見た目が変わります。", example: "まどのそば・机の上")
        case .join(let id):
            return PageGuide(what: "\(c.turn(id)?.title ?? "ターン")は、小問をまとめた 1区切り。小問の答えから文字をえらんで並べ、次へ進むための合言葉を作ります。",
                             example: "きぼう の「う」＋えんぴつ の「え」＋かがみ の「み」＋きいろ の「ろ」→「うえみろ」")
        case .finalePlace:
            return PageGuide(what: "最後の謎（大謎）のカードを部屋に置きます。置きたい所にスマホを近づけて「ここに置く」をおそう。")
        case .map:
            return PageGuide(what: "部屋全体をゆっくり映して、形をおぼえさせます。遊ぶときに、謎が同じ場所に出るようになります。")
        case .check:
            return PageGuide(what: "最後まで遊べるか、アプリが確かめました。赤い行があれば、タップして直そう。")
        }
    }
}

// MARK: - はじめに（全体の形と大きさ）

struct IntroPage: View {
    var model: EditorModel
    var canResize: Bool
    @State private var turns = 1
    @State private var questions = 3
    /// 選んでいる宝さがしのもと。nil なら自分で考える
    @State private var hunt: TreasureHunt?

    var body: some View {
        Form {
            if canResize {
                Section {
                    choice("ちいさな宝さがし", icon: "shippingbox.fill", "置くだけで遊べる・15分", selected: hunt == .small) { choose(.small) }
                    choice("大きな宝さがし", icon: "map.fill", "置くだけで遊べる・30分", selected: hunt == .large) { choose(.large) }
                    choice("時の番人", icon: "clock.fill", "時間の仕掛け・置くだけ・15分", selected: hunt == .time) { choose(.time) }
                    choice("うつりかわる部屋", icon: "sun.and.horizon.fill", "朝と夜を行き来・置くだけ・15分", selected: hunt == .room) { choose(.room) }
                    choice("時をこえる部屋", icon: "clock.arrow.2.circlepath", "100年前と未来を行き来・20分", selected: hunt == .era) { choose(.era) }
                    choice("自分で考える", icon: "pencil.and.outline", "問題も物語も自分で", selected: hunt == nil) { choose(nil) }
                }
                .onAppear {
                    hunt = model.untouchedHunt
                    // 作ったばかりのコースは、おすすめの宝さがしを選んでおく
                    if hunt == nil, model.course.turns.first?.questions.first?.prompt.text == "問題を書いてね" {
                        choose(.small)
                    } else if hunt == nil {
                        // 前に決めた大きさを出す
                        turns = max(model.course.turns.count, 1)
                        questions = max(model.course.turns.first?.questions.count ?? 3, 1)
                    }
                }
            }
            if canResize, hunt == nil {
                Section {
                    preset("かんたん", "謎 3つ・15分", 1, 3)
                    preset("ふつう", "謎 6つ・30分", 2, 3)
                    DisclosureGroup("数を自分で決める") {
                        Stepper("ターン（小問のまとまり）\(turns)つ", value: Binding(get: { turns }, set: { resize($0, questions) }), in: 1...3)
                        Stepper("1つのターンの小問（謎カード）\(questions)つ", value: Binding(get: { questions }, set: { resize(turns, $0) }), in: 1...6)
                    }
                } header: {
                    Text("大きさ")
                } footer: {
                    Text("謎の数は、あとで変えられます。")
                }
                Section("こんな謎解きができます") { CourseShapeDiagram() }
            } else if !canResize {
                Text("もう作り始めているよ。「はじめる」で続きへ。")
            }
        }
    }

    private func choose(_ size: TreasureHunt?) {
        if let size {
            model.startHunt(size)
        } else if hunt != nil {
            turns = 1
            questions = 3
            model.startBlank(turns: 1, questions: 3)
        }
        hunt = size
    }

    private func preset(_ name: String, _ detail: String, _ t: Int, _ q: Int) -> some View {
        choice(name, detail, selected: turns == t && questions == q) {
            resize(t, q)
        }
    }

    private func choice(_ name: String, icon: String? = nil, _ detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let icon {
                    Image(systemName: icon).font(.title2).foregroundStyle(selected ? .black : PlayStyle.goldText)
                        .frame(width: 48, height: 48)
                        .background(selected ? PlayStyle.gold : PlayStyle.gold.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).bold().foregroundStyle(.primary)
                    Text(detail).font(PlayStyle.small).foregroundStyle(.secondary)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(PlayStyle.green)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func resize(_ t: Int, _ q: Int) {
        turns = t
        questions = q
        let c = model.course
        guard c.turns.count != t || c.turns.contains(where: { $0.questions.count != q }) else { return }
        model.resize(turns: t, questions: q)
    }
}

/// コースの形の図（小問 → ヒントの言葉 → ターンの答え → … → 大謎 → 脱出）
struct CourseShapeDiagram: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            stage("1", "小問を解く", "部屋に置かれた謎カードを探して解く（何問か）", PlayStyle.blue)
            arrow("答えから 1文字ずつ集めると、ヒントの言葉になる")
            stage("2", "ターンの答えを見つける", "ヒントの言葉のとおりにすると見つかる。入れると次へ", PlayStyle.blue)
            arrow("1〜2 のまとまりが「ターン」。ゲームのステージと同じ")
            stage("3", "大謎", "これまでの謎をヒントに解く、最後の謎", PlayStyle.gold)
            arrow(nil)
            stage("🎉", "脱出成功！", "", PlayStyle.green)
        }
        .padding(.vertical, 4)
    }

    private func stage(_ n: String, _ title: String, _ detail: String, _ color: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(n).font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                .frame(width: 26, height: 26).background(color, in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 15, weight: .bold))
                if !detail.isEmpty { Text(detail).font(.system(size: 12)).foregroundStyle(.secondary) }
            }
        }
    }

    private func arrow(_ text: String?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down").font(.system(size: 12, weight: .bold)).foregroundStyle(.tertiary).frame(width: 26)
            if let text { Text(text).font(.system(size: 11)).foregroundStyle(.secondary) }
        }
    }
}

// MARK: - 言葉の意味

struct GlossarySheet: View {
    var guide: PageGuide
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("この画面でやること") {
                    Text(guide.what)
                    if let example = guide.example { Text("例）\(example)").foregroundStyle(.secondary) }
                }
                Section("全体の流れ") { CourseShapeDiagram() }
                Section("言葉") {
                    term("コース", "1 つの部屋の謎解き全体。")
                    term("小問", "部屋に置く謎カード 1 枚。「解く謎」（読んで考える）と「仕掛け」（部屋で何かすると答えが出る）の 2 種類。")
                    term("ターン", "小問をいくつかまとめた 1区切り。ゲームの「ステージ」と同じ。小問の答えから 1文字ずつ集めたヒントの言葉のとおりにして、ターンの答えを見つけると、次へ進める。")
                    term("大謎", "最後の謎。解くと脱出成功。")
                    term("置き場所", "部屋の中の、謎カードを置く所（机の上・壁など）。")
                    term("仕掛け", "「いつ（何をしたら）」「どうなる（何が起きる）」の組み合わせ。例：壁を見つめたら、文字が出る。")
                    term("謎の出し方", "謎をそのまま置くか、見つめる・こする・宝箱を開けるなどをしたら出るようにするか。")
                    term("部屋の地図", "部屋を映して保存したもの。遊ぶときに、同じ場所に謎を出すために使う。")
                }
            }
            .navigationTitle("くわしい説明")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("閉じる") { dismiss() } }
        }
    }

    private func term(_ word: String, _ meaning: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(word).bold()
            Text(meaning).font(PlayStyle.small).foregroundStyle(.secondary)
        }
    }
}
