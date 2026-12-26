import NazoCore
import SwiftUI

// MARK: - 全体マップ（手順の画面の一番上）

/// マップの丸 1 つ。小問なら「問題を考える」と「部屋に置く」の 2 ページをまとめる
struct MapNode: Identifiable {
    let id: String
    let label: String
    let icon: String
    /// ターンの名前（ターンの中の丸だけ）
    let group: String?
    let pages: [WizardPage]
    var done = false
}

/// コース全体の形を横に並べ、今どこを作っているかを光らせる。終わった所と今の所はタップで行ける
struct CourseMapBar: View {
    var nodes: [MapNode]
    var current: WizardPage
    var reachableIndex: Int
    var pages: [WizardPage]
    var go: (WizardPage) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(groups, id: \.key) { g in
                        if let name = g.name {
                            VStack(spacing: 2) {
                                Text(name).font(.system(size: 10, weight: .bold)).foregroundStyle(PlayStyle.blueText)
                                HStack(spacing: 4) { ForEach(g.nodes) { node($0) } }
                                    .padding(.horizontal, 6).padding(.vertical, 4)
                                    .background(PlayStyle.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                            }
                        } else {
                            ForEach(g.nodes) { node($0) }
                        }
                        if g.key != groups.last?.key {
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
                                .padding(.bottom, 18)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .onAppear { scroll(proxy) }
            .onChange(of: current) { withAnimation { scroll(proxy) } }
        }
        .background(Color(.secondarySystemBackground))
    }

    private struct Group {
        let key: String
        let name: String?
        var nodes: [MapNode]
    }

    /// ターンごとにまとめる
    private var groups: [Group] {
        var list: [Group] = []
        for n in nodes {
            if let g = n.group, let last = list.last, last.name == g {
                list[list.count - 1].nodes.append(n)
            } else {
                list.append(Group(key: n.group ?? n.id, name: n.group, nodes: [n]))
            }
        }
        return list
    }

    private func node(_ n: MapNode) -> some View {
        let isCurrent = n.pages.contains(current)
        let first = n.pages.compactMap { pages.firstIndex(of: $0) }.min() ?? 0
        let canGo = first <= reachableIndex
        return Button {
            // 小問の丸は、まだなら「問題を考える」、考え終わっていれば「部屋に置く」へ
            let target = n.pages.first { p in (pages.firstIndex(of: p) ?? 0) == reachableIndex } ?? n.pages[0]
            go(isCurrent ? current : target)
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    Circle()
                        .fill(isCurrent ? PlayStyle.gold : n.done ? PlayStyle.green : Color(.systemBackground))
                        .frame(width: 34, height: 34)
                        .overlay(Circle().stroke(isCurrent ? PlayStyle.gold : Color(.systemGray4), lineWidth: isCurrent ? 3 : 1))
                    Image(systemName: n.done && !isCurrent ? "checkmark" : n.icon)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(isCurrent ? .black : n.done ? .white : .secondary)
                }
                Text(n.label)
                    .font(.system(size: 10, weight: isCurrent ? .bold : .regular))
                    .foregroundStyle(isCurrent ? .primary : .secondary)
                    .lineLimit(1)
                    .frame(maxWidth: 56)
            }
            .frame(minWidth: PlayStyle.minTap)
            .contentShape(Rectangle())
            .opacity(canGo || isCurrent ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!canGo && !isCurrent)
        .id(n.id)
        .accessibilityLabel("\(n.group.map { "\($0)の" } ?? "")\(n.label)\(n.done ? "、できた" : "")\(isCurrent ? "、いまここ" : "")")
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        if let n = nodes.first(where: { $0.pages.contains(current) }) {
            proxy.scrollTo(n.id, anchor: .center)
        }
    }
}

// MARK: - このページでやること（見本つき）

struct ExplainCard: View {
    var page: WizardPage
    @State private var open: Bool

    /// AR で置くページは、カメラを広く見せたいので、はじめはたたんでおく
    init(page: WizardPage) {
        self.page = page
        _open = State(initialValue: !page.usesCamera)
    }

    var body: some View {
        let e = Self.text(page)
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { open.toggle() }
            } label: {
                HStack {
                    Label("このページでやること", systemImage: "lightbulb").font(.caption.bold())
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 11))
                }
                .foregroundStyle(PlayStyle.blueText)
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "開いている" : "とじている")
            if open {
                Text(e.what).font(.footnote).fixedSize(horizontal: false, vertical: true)
                if let example = e.example {
                    Text("例）\(example)").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, open ? 10 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlayStyle.blue.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
    }

    static func text(_ page: WizardPage) -> (what: String, example: String?) {
        switch page {
        case .intro:
            return ("作り方を選びます。はじめてなら「宝さがし」がおすすめ。上の丸は、これから作るものの地図です。", nil)
        case .info:
            return ("遊ぶ人が最初に読む「物語」を書きます。何が起きて、何をすれば脱出できるのかを短く。",
                    "おじいちゃんが部屋のどこかに宝箱の鍵を隠した。謎を解き、仕掛けを見つけて、宝箱を開けよう。")
        case .question:
            return ("部屋に置く謎カードを 1 枚作ります。答えはひらがなで。あとで答えの文字を取り出して、ターンの答えを作ります。",
                    "問題「絶望の反対は？」 正解「きぼう」")
        case .place:
            return ("いま作った謎カードを、部屋の中に置きます。カメラを置きたい所に向けて、黄色の輪が出たら「ここに置く」。",
                    "机の上・本棚の 2 段目・ドアの横の壁")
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
                    choice("ちいさな宝さがし", "謎 3つ＋海賊の宝箱（15 分くらい）", selected: hunt == .small) { choose(.small) }
                    choice("大きな宝さがし", "謎 6つ＋海賊の宝箱（30 分くらい）", selected: hunt == .large) { choose(.large) }
                    choice("自分で考える", "問題も物語も、はじめから作る", selected: hunt == nil) { choose(nil) }
                } header: {
                    Text("どうやって作る？")
                } footer: {
                    Text(hunt == nil ? "下で大きさを選んでね。"
                         : "物語・謎・仕掛けが もう入っているよ。部屋に置くだけで遊べて、問題や場所は あとから変えられます。")
                }
                .onAppear {
                    hunt = model.untouchedHunt
                    // 作ったばかりのコースは、おすすめの宝さがしを選んでおく
                    if hunt == nil, model.course.turns.first?.questions.first?.prompt.text == "問題を書いてね" { choose(.small) }
                }
            }
            Section("謎解きの流れ") {
                CourseShapeDiagram()
            }
            if canResize, hunt == nil {
                Section {
                    preset("かんたん", "ターン 1・小問 3（15 分くらい）", 1, 3)
                    preset("ふつう", "ターン 2・小問 3 ずつ（30 分くらい）", 2, 3)
                    Stepper("ターン \(turns)", value: $turns, in: 1...3)
                    Stepper("1 ターンの小問 \(questions)", value: $questions, in: 1...6)
                    Text("全部で 小問 \(turns * questions)・大謎 1").font(PlayStyle.small).foregroundStyle(.secondary)
                } header: {
                    Text("作る大きさ")
                } footer: {
                    Text("あとから足したり減らしたりもできます。決めたら下の「はじめる」。")
                }
                .onChange(of: turns) { apply() }
                .onChange(of: questions) { apply() }
                .onAppear {
                    turns = max(model.course.turns.count, 1)
                    questions = max(model.course.turns.first?.questions.count ?? 3, 1)
                }
            } else {
                Section {
                    Text("もう作り始めています。小問やターンは、とちゅうのページで足せます。")
                        .font(PlayStyle.small).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func choose(_ size: TreasureHunt?) {
        if let size {
            model.startHunt(size)
        } else if hunt != nil {
            model.startBlank(turns: 1, questions: 3)
        }
        hunt = size
    }

    private func preset(_ name: String, _ detail: String, _ t: Int, _ q: Int) -> some View {
        choice(name, detail, selected: turns == t && questions == q) {
            turns = t
            questions = q
        }
    }

    private func choice(_ name: String, _ detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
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

    private func apply() {
        let c = model.course
        guard c.turns.count != turns || c.turns.contains(where: { $0.questions.count != questions }) else { return }
        model.resize(turns: turns, questions: questions)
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
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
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
            .navigationTitle("言葉の意味")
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
