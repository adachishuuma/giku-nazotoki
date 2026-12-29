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

// MARK: - くわしい説明（右上の「？」の中）

enum PageHelp {
    static func text(_ page: WizardPage) -> (what: String, example: String?) {
        switch page {
        case .intro:
            return ("作り方を選びます。はじめてなら「宝さがし」がおすすめ。右上の一覧で、全体の流れと今いる所が分かります。", nil)
        case .title, .story:
            return ("遊ぶ人が最初に読む「物語」を書きます。何が起きて、何をすれば脱出できるのかを短く。",
                    "おじいちゃんが部屋のどこかに宝箱の鍵を隠した。謎を解き、仕掛けを見つけて、宝箱を開けよう。")
        case .question:
            return ("部屋に置く謎カードを 1 枚作ります。答えはひらがなで。あとで答えの文字を取り出して、ターンの答えを作ります。",
                    "問題「絶望の反対は？」 正解「きぼう」")
        case .place:
            return ("いま作った謎カードを、部屋の中に置きます。置きたい所までスマホを持っていって「ここに置く」。",
                    "机の上・本棚の 2 段目・ドアの横の壁")
        case .keyPlace:
            return ("宝箱のカギを部屋に隠します。遊ぶ人は部屋を探して、カギをタップすると拾えます。拾ったカギを宝箱に使うと開きます。",
                    "本棚のすき間・ソファの下・カーテンのかげ")
        case .turnWord:
            return ("先にこのターンのヒントの言葉を決めます。言葉の文字の数だけ小問を作り、それぞれの答えに 1 文字ずつ入れてもらいます。この言葉は答えではなく、次にやることのヒントです。",
                    "ヒントの言葉「つなげろ」→ 小問A の答えに「つ」、小問B に「な」…")
        case .turnAnswer:
            return ("このターンをまとめる問題用紙を作ります。マスは小問の答えから自動でできるので、その上と下に文を書きます。遊ぶ人が答えを見つけると、次へ進めます。",
                    "上「小問の場所を」＋マス「つなげろ」＋下「現れた一文字を言え」→ 光を結ぶと N が浮かぶ → 拡声器で「N」と叫ぶ")
        case .memoPlace:
            return ("メモを部屋に置きます。遊ぶ人はメモをタップすると拾えて、持ち物でいつでも読めます。",
                    "机の引き出しの前・時計の横")
        case .propPlace:
            return ("時刻で姿が変わる物を部屋に置きます。遊ぶ人が時計で部屋の時刻を変えると、朝・昼・夜で見た目が変わります。", "まどのそば・机の上")
        case .join:
            return ("このターンの小問の答えから文字を選んで並べ、ターンの答え（次へ進む合言葉）を作ります。",
                    "きぼう の「う」＋えんぴつ の「え」＋かがみ の「み」＋きいろ の「ろ」→「うえみろ」（上を見ろ）")
        case .finale:
            return ("最後の謎です。これまでに置いた謎や場所をヒントにして解く問題にすると、盛り上がります。",
                    "謎を置いていた場所を、解いた順につなぐと…？ → 7")
        case .finalePlace:
            return ("大謎のカードを部屋に置きます。", nil)
        case .map:
            return ("部屋全体をゆっくり映して、部屋の地図を保存します。遊ぶときに、同じ場所に謎が出るようになります。", nil)
        case .check:
            return ("最後まで遊べるか、アプリが確かめます。エラーがあれば、タップして直しましょう。", nil)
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
                        Stepper("ターン \(turns)", value: Binding(get: { turns }, set: { resize($0, questions) }), in: 1...3)
                        Stepper("1 ターンの小問 \(questions)", value: Binding(get: { questions }, set: { resize(turns, $0) }), in: 1...6)
                    }
                } header: {
                    Text("大きさ")
                }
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

/// コースの形の図（小問 → 文字をつなぐ → ターンの答え → … → 大謎 → 脱出）
struct CourseShapeDiagram: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            stage("1", "小問を解く", "部屋に置かれた謎カードを探して解く（何問か）", PlayStyle.blue)
            arrow("答えから文字を取り出して並べる")
            stage("2", "ターンの答え", "並べた文字が、次へ進む合言葉になる", PlayStyle.blue)
            arrow("1〜2 をくり返す（ターン 1・ターン 2…）")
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
    var page: WizardPage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("このページ") {
                    let help = PageHelp.text(page)
                    Text(help.what)
                    if let example = help.example { Text("例）\(example)").foregroundStyle(.secondary) }
                }
                Section("全体の流れ") { CourseShapeDiagram() }
                Section("言葉") {
                    term("コース", "1 つの部屋の謎解き全体。")
                    term("小問", "部屋に置く謎カード 1 枚。「解く謎」（読んで考える）と「仕掛け」（部屋で何かすると答えが出る）の 2 種類。")
                    term("ターン", "小問をいくつかまとめた区切り。小問の答えから文字を取り出して並べると、ターンの答えになり、次へ進める。")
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
