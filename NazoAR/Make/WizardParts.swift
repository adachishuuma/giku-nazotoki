import NazoCore
import SwiftUI

// MARK: - 全体を見る

/// 全体の行 1 つ。小問なら、考えるページと置くページをまとめる
struct MapNode: Identifiable {
    let id: String
    let label: String
    let icon: String
    /// まとまりの名前（はじめに・ターン1・最後の謎・しあげ）
    let group: String
    let pages: [WizardPage]
    /// 何をする所か（ひとこと）
    var detail: String = ""
    var done = false
}

/// 作る画面のいちばん上の帯。押すと「作る手順の地図」が開く（地図だと分かるように、絵と文字で出す）
struct MapBar: View {
    var nodes: [MapNode]
    var current: WizardPage
    var open: () -> Void

    var body: some View {
        let doneCount = nodes.filter(\.done).count
        let here = nodes.first { $0.pages.contains(current) }
        Button(action: open) {
            HStack(spacing: 10) {
                Image(systemName: "map.fill")
                    .font(.headline)
                    .foregroundStyle(.black)
                    .frame(width: 34, height: 34)
                    .background(PlayStyle.gold, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("手順の地図").font(.subheadline.bold())
                        if let here {
                            Text("いま：\(here.group == "はじめに" || here.group == "しあげ" || here.group == "最後の謎" ? "" : here.group + "・")\(here.label)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    // 手順の数だけ並べたマス（できた・いまここ・まだ）
                    HStack(spacing: 3) {
                        ForEach(nodes) { n in
                            Capsule()
                                .fill(n.done ? PlayStyle.green : n.pages.contains(current) ? PlayStyle.gold : Color(.tertiarySystemFill))
                                .frame(height: 6)
                        }
                    }
                }
                Text("\(doneCount)/\(nodes.count)").font(.caption.monospacedDigit().bold()).foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("手順の地図を開く。\(nodes.count) 手順のうち \(doneCount) できた")
    }
}

/// 作る手順の全体の地図。すごろくのように、上から下へ 1 本の道でつないで並べる。
/// まとまり（はじめに・ターン・最後の謎・しあげ）ごとに色の札を立て、いまここ・できた・まだ を絵で見せる。
/// 終わった所と今の所はタップで行ける。行ごとに、その手順のムービーも見られる
struct CourseMapSheet: View {
    var nodes: [MapNode]
    var current: WizardPage
    var reachableIndex: Int
    var pages: [WizardPage]
    var go: (WizardPage) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let doneCount = nodes.filter(\.done).count
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        summary(doneCount: doneCount)
                            .padding(.bottom, 18)
                        ForEach(Array(groups.enumerated()), id: \.offset) { gi, g in
                            groupBanner(g, index: gi)
                            ForEach(Array(g.enumerated()), id: \.element.id) { i, n in
                                stop(n, number: number(of: n), last: gi == groups.count - 1 && i == g.count - 1)
                                    .id(n.id)
                            }
                        }
                        goal
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .onAppear {
                    if let here = nodes.first(where: { $0.pages.contains(current) }) { proxy.scrollTo(here.id, anchor: .center) }
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("作る手順の地図")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("閉じる") { dismiss() } }
        }
        .presentationDetents([.large])
    }

    /// 上の まとめ：まとまりごとの進み具合
    private func summary(doneCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(nodes.count) 手順のうち \(doneCount) できた").font(.headline)
                Spacer()
                Text("\(Int(Double(doneCount) / Double(max(nodes.count, 1)) * 100))%").font(.headline.monospacedDigit()).foregroundStyle(PlayStyle.greenText)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { gi, g in
                        let d = g.filter(\.done).count
                        HStack(spacing: 4) {
                            Image(systemName: d == g.count ? "checkmark.circle.fill" : Self.groupIcon(g[0].group))
                            Text(g[0].group).lineLimit(1)
                            Text("\(d)/\(g.count)").monospacedDigit()
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Self.groupColor(gi, g[0].group).opacity(d == g.count ? 0.35 : 0.15), in: Capsule())
                        if gi < groups.count - 1 {
                            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            HStack(spacing: 14) {
                legend("checkmark.circle.fill", PlayStyle.green, "できた")
                legend("mappin.circle.fill", PlayStyle.goldText, "いまここ")
                legend("lock.circle", .secondary, "まだ進めない")
            }
            .font(.caption)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func legend(_ icon: String, _ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(color)
            Text(text).foregroundStyle(.secondary)
        }
    }

    /// まとまりの札
    private func groupBanner(_ g: [MapNode], index: Int) -> some View {
        let color = Self.groupColor(index, g[0].group)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: Self.groupIcon(g[0].group))
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(color, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(g[0].group).font(.title3.bold())
                Text(Self.groupNote(g[0].group)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, index == 0 ? 0 : 6)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// 道の上の 1 つの手順
    private func stop(_ n: MapNode, number: Int, last: Bool) -> some View {
        let here = n.pages.contains(current)
        let first = n.pages.compactMap { pages.firstIndex(of: $0) }.min() ?? 0
        let locked = first > reachableIndex && !here
        let tint: Color = n.done ? PlayStyle.green : here ? PlayStyle.gold : Color(.systemGray3)
        return HStack(alignment: .top, spacing: 12) {
            // 道（線）と、手順の丸
            VStack(spacing: 0) {
                Rectangle().fill(Color(.systemGray4)).frame(width: 4, height: 10)
                ZStack {
                    Circle().fill(tint).frame(width: here ? 40 : 32, height: here ? 40 : 32)
                    if n.done {
                        Image(systemName: "checkmark").font(.subheadline.bold()).foregroundStyle(.white)
                    } else if here {
                        Image(systemName: "mappin").font(.headline.bold()).foregroundStyle(.black)
                    } else if locked {
                        Image(systemName: "lock.fill").font(.caption.bold()).foregroundStyle(.white)
                    } else {
                        Text("\(number)").font(.subheadline.bold().monospacedDigit()).foregroundStyle(.white)
                    }
                }
                .frame(width: 40)
                Rectangle().fill(Color(.systemGray4)).frame(width: 4).frame(maxHeight: .infinity)
            }
            .frame(width: 40)
            // 手順のカード
            HStack(spacing: 10) {
                Button {
                    // 途中の謎なら、まだの所から
                    go(here ? current : n.pages.first { pages.firstIndex(of: $0) == reachableIndex } ?? n.pages[0])
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: n.icon)
                            .font(.title3)
                            .foregroundStyle(here ? .black : PlayStyle.goldText)
                            .frame(width: 40, height: 40)
                            .background(here ? PlayStyle.gold : PlayStyle.gold.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(n.label).font(.body.weight(here ? .bold : .semibold)).foregroundStyle(.primary).lineLimit(2)
                                if here {
                                    Text("いまここ").font(.caption2.bold()).foregroundStyle(.black)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(PlayStyle.gold, in: Capsule())
                                }
                            }
                            if !n.detail.isEmpty {
                                Text(n.detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(locked)
                if let page = n.pages.first {
                    PageMovieButton(range: CreationWizardView.movieRange(page))
                }
            }
            .padding(10)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                if here { RoundedRectangle(cornerRadius: 14).stroke(PlayStyle.gold, lineWidth: 2.5) }
            }
            .padding(.vertical, 5)
        }
        .opacity(locked ? 0.45 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(number)、\(n.label)、\(n.done ? "できた" : here ? "いまここ" : locked ? "まだ進めない" : "まだ")")
    }

    /// 道のおわり
    private var goal: some View {
        HStack(spacing: 12) {
            Image(systemName: "flag.checkered")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(nodes.allSatisfy(\.done) ? PlayStyle.green : Color(.systemGray3), in: Circle())
            Text(nodes.allSatisfy(\.done) ? "完成！ 遊べるコースになりました" : "ゴール：遊べるコースの完成")
                .font(.headline)
                .foregroundStyle(nodes.allSatisfy(\.done) ? PlayStyle.greenText : .secondary)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }

    /// 上から何番目の手順か
    private func number(of n: MapNode) -> Int { (nodes.firstIndex { $0.id == n.id } ?? 0) + 1 }

    /// まとまりの説明
    static func groupNote(_ group: String) -> String {
        switch group {
        case "はじめに": "遊ぶ人が最初に見る、コースの名前と物語"
        case "最後の謎": "ここまでの答えをヒントに解く、最後の謎（大謎）"
        case "しあげ": "部屋を保存して、最後まで遊べるか確かめる"
        default: "小問を作って部屋に置き、答えの文字でキーワードを作る。ここまでで 1 区切り（ターン）"
        }
    }

    static func groupIcon(_ group: String) -> String {
        switch group {
        case "はじめに": "book.fill"
        case "最後の謎": "flag.checkered"
        case "しあげ": "checkmark.seal.fill"
        default: "puzzlepiece.fill"
        }
    }

    /// まとまりの色（ターンは順に色を変える）
    static func groupColor(_ index: Int, _ group: String) -> Color {
        switch group {
        case "はじめに": .indigo
        case "最後の謎": .red
        case "しあげ": PlayStyle.green
        default: [Color.blue, .teal, .orange, .purple, .pink][max(index - 1, 0) % 5]
        }
    }

    /// 同じまとまりの行をまとめる
    private var groups: [[MapNode]] {
        nodes.reduce(into: []) { list, n in
            if let last = list.last?.last, last.group == n.group { list[list.count - 1].append(n) } else { list.append([n]) }
        }
    }
}

// MARK: - くわしい説明（右上の「？」の中）

enum PageHelp {
    /// 作る手順のページごとの「このページでやること」と例。言葉を知らない人にも分かるように、ふだんの言葉で書く
    static func text(_ page: WizardPage) -> (what: String, example: String?) {
        switch page {
        case .intro:
            return ("作り方を選びます。はじめてなら、謎がもう用意してある「おまかせ」がおすすめ。部屋に置くだけで遊べます。", nil)
        case .title:
            return ("コースの名前を決めます。遊ぶ人が最初に見る題名です。", "消えた宝箱の鍵・おばけ屋敷から脱出せよ")
        case .story:
            return ("遊ぶ人が最初に読む「物語」を書きます。何が起きて、何をすれば脱出できるのかを 2〜3 行で。",
                    "おじいちゃんが部屋のどこかに宝箱の鍵を隠した。謎を解いて、宝箱を開けよう。")
        case .question:
            return ("部屋にかくす謎カード（小問）を 1 枚作ります。問題と正解を書くだけでOK。答えが ことば か 数字 かを選べます。",
                    "問題「絶望の反対は？」 正解「きぼう」")
        case .place:
            return ("いま作った謎カードを、部屋の中に置きます。置きたい所までスマホを持っていって「ここに置く」を押すと、そのスマホの位置に置かれます。",
                    "机の上・本棚の 2 段目・ドアの横の壁")
        case .keyPlace:
            return ("宝箱のカギを部屋に隠します。遊ぶ人は部屋を探して、カギをタップすると拾えます。拾ったカギを宝箱に使うと開きます。",
                    "本棚のすき間・ソファの下・カーテンのかげ")
        case .turnWord:
            return ("このターンのキーワードを決めます。遊ぶ人は、小問の答えから 1 文字ずつ取り出して並べ、このキーワードを見つけます。文字の数だけ、ことばが答えの小問を作ります。",
                    "キーワード「うえみろ」→ 小問A の答えに「う」、小問B に「え」…")
        case .turnAnswer:
            return ("ターンのしめくくりに、遊ぶ人が答えを書きこむ「問題用紙」を作ります。下の見本が、遊ぶ人に見える紙です（マスは自動でできます）。あなたは、ターンの答えを決めます。",
                    "紙の文「小問の場所を つなげろ。現れた形を答えよ」→ ターンの答え「N」")
        case .memoPlace:
            return ("メモを部屋に置きます。遊ぶ人はメモをタップすると拾えて、持ち物でいつでも読めます。",
                    "机の引き出しの前・時計の横")
        case .propPlace:
            return ("時刻で姿が変わる物を部屋に置きます。遊ぶ人が時計で部屋の時刻を変えると、朝・昼・夜で見た目が変わります。", "まどのそば・机の上")
        case .join:
            return ("小問の答えの文字をタップして並べ、このターンのキーワード（次へ進む合言葉）を作ります。ことばが答えの小問だけ使えます。",
                    "きぼう の「う」＋えんぴつ の「え」＋かがみ の「み」＋きいろ の「ろ」→「うえみろ」（上を見ろ）")
        case .finale:
            return ("最後の謎（大謎）を作ります。これまでの答えや、謎を置いた場所をヒントにして解く問題にすると盛り上がります。",
                    "謎を置いていた場所を、解いた順に線でつなぐと…？ → 7")
        case .finalePlace:
            return ("大謎のカードを部屋に置きます。", nil)
        case .map:
            return ("部屋全体をゆっくり映して、部屋の地図を保存します。遊ぶときに、同じ場所に謎が出るようになります。", nil)
        case .check:
            return ("最後まで遊べるか、アプリが確かめます。赤い所があれば、タップして直しましょう。", nil)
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
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("はじめてなら、まずムービーで全体の形を見よう").font(.subheadline.bold())
                    CourseMovieButton()
                }
                .padding(.vertical, 4)
            }
            if canResize {
                Section {
                    choice("ちいさな宝さがし", icon: "shippingbox.fill", "置くだけで遊べる・15分", selected: hunt == .small) { choose(.small) }
                    choice("大きな宝さがし", icon: "map.fill", "置くだけで遊べる・30分", selected: hunt == .large) { choose(.large) }
                    choice("時の番人", icon: "clock.fill", "時間の仕掛け・置くだけ・15分", selected: hunt == .time) { choose(.time) }
                    choice("うつりかわる部屋", icon: "sun.and.horizon.fill", "朝と夜を行き来・置くだけ・15分", selected: hunt == .room) { choose(.room) }
                    choice("時をこえる部屋", icon: "clock.arrow.2.circlepath", "100年前と未来を行き来・20分", selected: hunt == .era) { choose(.era) }
                } header: {
                    Text("おまかせ（いちばん手軽・置くだけで遊べる）")
                }
                Section {
                    choice("自分で考える", icon: "pencil.and.outline", "問題も物語も自分で", selected: hunt == nil) { choose(nil) }
                } header: {
                    Text("自分で作る")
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
