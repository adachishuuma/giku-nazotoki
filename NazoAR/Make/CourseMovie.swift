import AVFoundation
import SwiftUI

/// 謎解きの全体の形と、作る人がやることを、自動で進む短いムービーで見せる（作る画面のはじめに 1 回出す）。
/// 絵は SF Symbols と文字だけで描く（外部の動画は使わない）。
struct CourseMovieView: View {
    /// 見せる場面（各ページの「ムービー」から開くと、その手順の場面だけ）。nil なら全部
    var range: ClosedRange<Int>? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scene = 0
    /// 一部だけ見ていたのを「全部見る」に広げた
    @State private var showAll = false
    /// 場面の中の、動きの段階
    @State private var step = 0
    /// 場面の中の半分：0 = 作る画面で、1 = 遊ぶとこう見える
    @State private var phase = 0
    @State private var playing = true
    @State private var runner: Task<Void, Never>?

    /// 今見せている場面の範囲
    private var bounds: ClosedRange<Int> {
        showAll ? 0...(MovieScene.all.count - 1) : (range ?? 0...(MovieScene.all.count - 1))
    }
    private var atEnd: Bool { scene == bounds.upperBound && phase == 1 && step >= MovieScene.all[scene].steps }

    /// 場面のはじめの半分（作る画面の見本がない場面は、遊ぶ側から）
    private func startPhase(_ i: Int) -> Int { MovieScene.all[i].make == nil ? 1 : 0 }

    var body: some View {
        let s = MovieScene.all[scene]
        VStack(spacing: 0) {
            HStack {
                Text("作り方ムービー").font(.headline)
                Spacer()
                Button("とじる") { dismiss() }.bold()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            // 何場面目か
            HStack(spacing: 6) {
                ForEach(Array(bounds), id: \.self) { i in
                    Capsule().fill(i < scene ? PlayStyle.gold : i == scene ? PlayStyle.gold.opacity(0.9) : Color(.tertiarySystemFill))
                        .frame(height: 5)
                }
            }
            .padding(.horizontal, 20)
            .accessibilityLabel("\(bounds.count) 場面のうち \(scene - bounds.lowerBound + 1) 場面目")

            VStack(spacing: 18) {
                Text(s.title)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .id("title\(scene)")
                    .transition(.opacity)
                if s.make != nil {
                    HStack(spacing: 6) {
                        phaseChip(0, "① 作る画面で")
                        Image(systemName: "arrow.right").font(.caption.bold()).foregroundStyle(.secondary)
                        phaseChip(1, "② 遊ぶと こう見える")
                    }
                }
                Group {
                    if phase == 0, let m = s.make {
                        if let video = MovieScene.url(m.video) {
                            LoopingVideo(url: video).id(video)
                        } else {
                            MakeStage(make: m, step: step)
                        }
                    } else if let video = s.videoURL {
                        // 実際の映像があれば、それを流す（くり返し）
                        LoopingVideo(url: video).id(video)
                    } else {
                        MovieStage(scene: scene, step: step)
                    }
                }
                    .frame(maxWidth: .infinity)
                    .frame(height: 240)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
                Text(phase == 0 ? s.make?.caption ?? s.caption : s.caption)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .id("caption\(scene)-\(phase)")
                    .transition(.opacity)
            }
            .padding(20)
            .frame(maxHeight: .infinity)

            HStack(spacing: 14) {
                Button { go(scene - 1) } label: { Image(systemName: "backward.fill").frame(width: 52, height: 52) }
                    .disabled(scene == bounds.lowerBound)
                    .accessibilityLabel("前の場面")
                Button {
                    if atEnd {
                        go(bounds.lowerBound)
                    } else {
                        playing.toggle()
                        if playing { run() } else { runner?.cancel() }
                    }
                } label: {
                    Image(systemName: atEnd ? "arrow.counterclockwise" : playing ? "pause.fill" : "play.fill")
                        .font(.title2)
                        .frame(width: 64, height: 64)
                        .background(PlayStyle.gold, in: Circle())
                        .foregroundStyle(.black)
                }
                .accessibilityLabel(playing ? "止める" : "再生する")
                Button { go(scene + 1) } label: { Image(systemName: "forward.fill").frame(width: 52, height: 52) }
                    .disabled(scene == bounds.upperBound)
                    .accessibilityLabel("次の場面")
            }
            .font(.title3)
            .padding(.bottom, range != nil && !showAll ? 8 : 24)
            if range != nil && !showAll {
                Button("はじめから全部見る") {
                    showAll = true
                    go(0)
                }
                .font(.subheadline.bold())
                .padding(.bottom, 20)
            }
        }
        .onAppear {
            scene = bounds.lowerBound
            phase = startPhase(scene)
            run()
        }
        .onDisappear { runner?.cancel() }
    }

    private func go(_ i: Int) {
        guard bounds.contains(i) else { return }
        runner?.cancel()
        withAnimation(.easeInOut(duration: 0.3)) {
            scene = i
            step = 0
            phase = startPhase(i)
        }
        playing = true
        run()
    }

    /// 「作る画面で」「遊ぶと」の札（押すとそちらを見せる）
    private func phaseChip(_ p: Int, _ text: String) -> some View {
        Button {
            runner?.cancel()
            withAnimation(.easeInOut(duration: 0.3)) {
                phase = p
                step = 0
            }
            playing = true
            run()
        } label: {
            Text(text)
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(phase == p ? PlayStyle.gold : Color(.tertiarySystemFill), in: Capsule())
                .foregroundStyle(phase == p ? .black : .secondary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(phase == p ? .isSelected : [])
    }

    /// 映像の長さ（秒）。読めなければ 4 秒
    private func length(_ url: URL) async -> Double {
        guard let d = try? await AVURLAsset(url: url).load(.duration) else { return 4 }
        let sec = d.seconds
        return sec.isFinite && sec > 0 ? sec : 4
    }

    /// 動きの段階を 1 つずつ進める
    private func animateSteps(to count: Int) async {
        while step < count {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 400 : 750))
            if Task.isCancelled { return }
            withAnimation(.spring(duration: 0.5)) { step += 1 }
        }
    }

    /// 場面の中の動きを順に進め、終わったら次の場面へ
    private func run() {
        runner?.cancel()
        runner = Task { @MainActor in
            while !Task.isCancelled {
                let s = MovieScene.all[scene]
                // ① 作る画面で
                if phase == 0, let m = s.make {
                    if let url = MovieScene.url(m.video) {
                        try? await Task.sleep(for: .seconds(await length(url)))
                    } else {
                        await animateSteps(to: m.lines.count)
                        try? await Task.sleep(for: .seconds(2.5))
                    }
                    if Task.isCancelled { return }
                    withAnimation(.easeInOut(duration: 0.3)) {
                        phase = 1
                        step = 0
                    }
                }
                // ② 遊ぶと こう見える
                if let url = s.videoURL {
                    try? await Task.sleep(for: .seconds(await length(url)))
                    if Task.isCancelled { return }
                    step = s.steps
                } else {
                    await animateSteps(to: s.steps)
                    if Task.isCancelled { return }
                    // 読む時間
                    try? await Task.sleep(for: .seconds(s.hold))
                }
                if Task.isCancelled { return }
                guard scene < bounds.upperBound else {
                    playing = false
                    return
                }
                withAnimation(.easeInOut(duration: 0.3)) {
                    scene += 1
                    step = 0
                    phase = startPhase(scene)
                }
            }
        }
    }
}

/// ムービーの 1 場面（文と、動きの段階の数）
struct MovieScene {
    var title: String
    var caption: String
    var steps: Int
    var hold: Double
    /// 実際の映像のファイル名（アプリに入れた movie_〇〇.mp4 / .mov）。あればアニメの代わりに流す
    var video: String? = nil
    /// 作る画面では、どのページで何を入れるか（遊ぶ側の見え方と結び付ける）
    var make: MakeSide? = nil

    var videoURL: URL? { Self.url(video) }

    /// アプリに入れた映像（movie_〇〇.mp4 / .mov）
    static func url(_ name: String?) -> URL? {
        guard let name else { return nil }
        return Bundle.main.url(forResource: name, withExtension: "mp4") ?? Bundle.main.url(forResource: name, withExtension: "mov")
    }

    /// 作る画面の側：ページの見出しと、入れる中身の見本
    struct MakeSide {
        var icon: String
        /// 作る画面のページの見出し（作る画面と同じ言葉）
        var page: String
        var caption: String
        /// 入れる欄と、その見本
        var lines: [(label: String, value: String)]
        /// 作る画面の映像（movie_make_〇〇.mp4 / .mov）
        var video: String
    }

    /// 場面の番号（各ページから飛ぶため）
    enum Key: Int {
        case room = 0, solve, pick, keyword, paper, finale, todo, easy
    }

    static func range(_ a: Key, _ b: Key? = nil) -> ClosedRange<Int> { a.rawValue...(b ?? a).rawValue }

    static let all: [MovieScene] = [
        MovieScene(title: "部屋が 脱出ゲームになる",
                   caption: "あなた（作る人）が、部屋のあちこちに「謎カード」をかくします。遊ぶ人は、スマホで部屋を映して探します。",
                   steps: 3, hold: 2.5, video: "movie_room",
                   make: MakeSide(icon: "mappin.and.ellipse", page: "置きたい所に向けよう",
                                  caption: "作る画面では、謎を書いたあと、カメラで部屋を映して「ここに置く」を押します。",
                                  lines: [("カメラ", "机の上に向ける"), ("ボタン", "「ここに置く」"), ("できた", "置けた！")],
                                  video: "movie_make_place")),
        MovieScene(title: "① 謎カード（小問）を解く",
                   caption: "見つけた謎カードを読んで、答えを考えます。この 1 枚 1 枚を「小問」とよびます。",
                   steps: 4, hold: 2.5, video: "movie_solve",
                   make: MakeSide(icon: "questionmark.bubble.fill", page: "問題と答えを書こう",
                                  caption: "作る画面の「問題と答えを書こう」で、問題と正解を入れると、謎カードが 1 枚できます。",
                                  lines: [("① 問題", "未来への のぞみ を ひらがな 3 文字で"), ("② 答えの種類", "ことば"), ("③ 正解", "きぼう")],
                                  video: "movie_make_question")),
        MovieScene(title: "② 答えから 1 文字ずつ取り出す",
                   caption: "小問の答えから、決めた場所の 1 文字を取り出します。ことばが答えの小問だけ使います。",
                   steps: 4, hold: 2.5,
                   make: MakeSide(icon: "link", page: "文字をえらんでキーワードを作ろう",
                                  caption: "作る画面の「文字をえらんでキーワードを作ろう」で、どの答えの何文字目を使うかを選びます。",
                                  lines: [("小問 A の答え", "き ぼ ［う］"), ("小問 B の答え", "［え］ん ぴ つ"), ("小問 C の答え", "か が ［み］"), ("小問 D の答え", "き い ［ろ］")],
                                  video: "movie_make_pick")),
        MovieScene(title: "③ 並べるとキーワード",
                   caption: "取り出した文字を並べると、次にやることが分かるキーワードになります。ここまでの区切りを「ターン」とよびます。",
                   steps: 3, hold: 3,
                   make: MakeSide(icon: "key.horizontal.fill", page: "このターンのキーワードを決めよう",
                                  caption: "作る画面の「このターンのキーワードを決めよう」で、先にキーワードを決めると、小問の答えに使う文字が決まります。",
                                  lines: [("キーワード", "うえみろ（上を見ろ）"), ("小問の数", "ことばの答え 4 つ"), ("できた", "キーワードが決まった！")],
                                  video: "movie_make_keyword")),
        MovieScene(title: "④ 問題用紙にまとめる",
                   caption: "遊ぶ人は、小問の答えを「問題用紙」のマスに書きます。印の行を横に読むとキーワード。それをヒントに、ターンの答えを出します。",
                   steps: 4, hold: 3, video: "movie_paper",
                   make: MakeSide(icon: "doc.text.fill", page: "ターンのまとめ（問題用紙）を作ろう",
                                  caption: "作る画面の「ターンのまとめ（問題用紙）を作ろう」で、紙に書く文と、ターンの答えを入れます。",
                                  lines: [("紙に書く文", "印の行を横に読んで、その通りにせよ"), ("ターンの答え", "まど"), ("見本", "遊ぶ人に見える紙を確かめる")],
                                  video: "movie_make_paper")),
        MovieScene(title: "⑤ 最後の謎（大謎）で脱出！",
                   caption: "ターンをいくつか進めたら、最後に「大謎」。これまでの答えをヒントに解いたら、脱出成功です。",
                   steps: 3, hold: 2.5, video: "movie_finale",
                   make: MakeSide(icon: "flag.checkered", page: "最後の謎：問題と答えを書こう",
                                  caption: "作る画面の「最後の謎」で、これまでの答えを使う問題と、脱出の答えを入れます。",
                                  lines: [("① 問題", "これまでの答えを つなげると？"), ("③ 正解", "だっしゅつ"), ("置く", "部屋のどこかに置く")],
                                  video: "movie_make_finale")),
        MovieScene(title: "あなたがやること",
                   caption: "画面の案内にそって、上から順に進めれば完成します。わからない言葉は、右上の「？」でいつでも見られます。",
                   steps: 5, hold: 3),
        MovieScene(title: "めんどうなら「おまかせ」",
                   caption: "謎も物語も、もう用意してあるコースを選べば、部屋に置くだけで遊べます。",
                   steps: 2, hold: 3),
    ]
}

/// 場面の絵
/// 作る画面の見本（スマホの画面の形に、ページの見出しと入れる欄を順に出す）
private struct MakeStage: View {
    var make: MovieScene.MakeSide
    var step: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: make.icon).foregroundStyle(PlayStyle.gold)
                Text(make.page).font(.subheadline.bold()).lineLimit(2).minimumScaleFactor(0.8)
            }
            ForEach(Array(make.lines.enumerated()), id: \.offset) { i, line in
                VStack(alignment: .leading, spacing: 2) {
                    Text(line.label).font(.caption2).foregroundStyle(.secondary)
                    Text(line.value)
                        .font(.footnote)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 8))
                }
                .opacity(i < step ? 1 : 0.15)
                .scaleEffect(i < step ? 1 : 0.97, anchor: .leading)
            }
        }
        .padding(12)
        .frame(width: 250)
        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.secondary.opacity(0.35), lineWidth: 1.5))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("作る画面の「\(make.page)」")
    }
}

private struct MovieStage: View {
    var scene: Int
    var step: Int

    var body: some View {
        switch scene {
        case 0: room
        case 1: solve
        case 2: pick
        case 3: keyword
        case 4: paper
        case 5: finale
        case 6: todo
        default: easy
        }
    }

    // 部屋にカードをかくす
    private var room: some View {
        ZStack {
            HStack(spacing: 34) {
                spot("books.vertical.fill", "本棚", shown: step >= 1)
                spot("sofa.fill", "ソファ", shown: step >= 2)
                spot("lamp.desk.fill", "机", shown: step >= 3)
            }
            Image(systemName: "iphone.gen3")
                .font(.system(size: 42))
                .foregroundStyle(PlayStyle.blue)
                .offset(x: step >= 3 ? 90 : -90, y: 80)
                .opacity(step >= 1 ? 1 : 0)
        }
    }

    private func spot(_ icon: String, _ name: String, shown: Bool) -> some View {
        VStack(spacing: 6) {
            card("?", color: PlayStyle.gold)
                .scaleEffect(shown ? 1 : 0.2)
                .opacity(shown ? 1 : 0)
            Image(systemName: icon).font(.system(size: 34)).foregroundStyle(.secondary)
            Text(name).font(.caption).foregroundStyle(.secondary)
        }
    }

    // カードを解く
    private var solve: some View {
        let words = ["きぼう", "えんぴつ", "かがみ", "きいろ"]
        return VStack(spacing: 10) {
            ForEach(words.indices, id: \.self) { i in
                HStack(spacing: 10) {
                    card("小問\(["A", "B", "C", "D"][i])", color: PlayStyle.gold, small: true)
                    Image(systemName: "arrow.right").foregroundStyle(.tertiary)
                    Text(step > i ? words[i] : "？")
                        .font(.title3.bold())
                        .frame(width: 110, alignment: .leading)
                        .foregroundStyle(step > i ? .primary : .tertiary)
                }
            }
        }
    }

    // 1 文字を取り出す
    private var pick: some View {
        let rows: [(String, Int)] = [("きぼう", 2), ("えんぴつ", 0), ("かがみ", 2), ("きいろ", 2)]
        return VStack(spacing: 8) {
            ForEach(rows.indices, id: \.self) { r in
                let letters = Array(rows[r].0)
                HStack(spacing: 4) {
                    ForEach(letters.indices, id: \.self) { i in
                        let hit = i == rows[r].1 && step > r
                        Text(String(letters[i]))
                            .font(.title3.bold())
                            .frame(width: 36, height: 36)
                            .background(hit ? PlayStyle.gold : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 7))
                            .scaleEffect(hit ? 1.15 : 1)
                    }
                }
            }
        }
    }

    // 並べるとキーワード
    private var keyword: some View {
        VStack(spacing: 18) {
            HStack(spacing: 6) {
                ForEach(Array("うえみろ").indices, id: \.self) { i in
                    Text(String(Array("うえみろ")[i]))
                        .font(.title.bold())
                        .frame(width: 50, height: 54)
                        .background(PlayStyle.gold, in: RoundedRectangle(cornerRadius: 10))
                        .offset(y: step >= 1 ? 0 : CGFloat(30 + i * 12))
                        .opacity(step >= 1 ? 1 : 0)
                }
            }
            Text("→「上を見ろ」")
                .font(.title2.bold())
                .opacity(step >= 2 ? 1 : 0)
            Label("天井に 次の謎があった！", systemImage: "arrow.up.circle.fill")
                .font(.headline)
                .foregroundStyle(PlayStyle.blueText)
                .opacity(step >= 3 ? 1 : 0)
        }
    }

    // 問題用紙：答えを縦に書くと、印の行にキーワードが並ぶ
    private var paper: some View {
        let cols: [(String, Int)] = [("きぼう", 2), ("えんぴつ", 0), ("かがみ", 2), ("きいろ", 2)]
        let top = 2
        return VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                ForEach(cols.indices, id: \.self) { c in
                    let letters = Array(cols[c].0)
                    VStack(spacing: 3) {
                        ForEach(0..<(top - cols[c].1), id: \.self) { _ in Color.clear.frame(width: 30, height: 30) }
                        ForEach(letters.indices, id: \.self) { i in
                            let mark = i == cols[c].1
                            Text(step > c ? String(letters[i]) : "")
                                .font(.headline)
                                .frame(width: 30, height: 30)
                                .background(mark ? PlayStyle.gold.opacity(step >= 4 ? 0.9 : 0.35) : Color.white,
                                            in: RoundedRectangle(cornerRadius: 4))
                                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black.opacity(0.3)))
                        }
                    }
                }
            }
            Text(step >= 4 ? "印の行 →「うえみろ」" : "答えをマスに書く…")
                .font(.headline)
        }
    }

    // ターン → 大謎 → 脱出
    private var finale: some View {
        HStack(spacing: 8) {
            stage("ターン1", "rectangle.stack.fill", PlayStyle.blue, shown: step >= 1)
            Image(systemName: "arrow.right").foregroundStyle(.tertiary)
            stage("ターン2", "rectangle.stack.fill", PlayStyle.blue, shown: step >= 1)
            Image(systemName: "arrow.right").foregroundStyle(.tertiary)
            stage("大謎", "flag.checkered", PlayStyle.goldText, shown: step >= 2)
            Image(systemName: "arrow.right").foregroundStyle(.tertiary)
            stage("脱出！", "door.left.hand.open", PlayStyle.green, shown: step >= 3)
        }
        .padding(.horizontal, 8)
    }

    private func stage(_ name: String, _ icon: String, _ color: Color, shown: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 26)).foregroundStyle(color)
            Text(name).font(.caption.bold())
        }
        .opacity(shown ? 1 : 0.15)
        .scaleEffect(shown ? 1 : 0.85)
    }

    // 作る人がやること
    private var todo: some View {
        let items = ["コースの名前と物語を書く", "小問（問題と答え）を書く", "キーワードと問題用紙を決める", "謎を部屋に置く（AR）", "試しに遊んで完成"]
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(items.indices, id: \.self) { i in
                HStack(spacing: 10) {
                    Image(systemName: step > i ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(step > i ? PlayStyle.green : Color.secondary)
                    Text("\(i + 1). \(items[i])").font(.subheadline.bold())
                }
            }
        }
    }

    // おまかせ
    private var easy: some View {
        VStack(spacing: 14) {
            Label("おまかせ（置くだけで遊べる）", systemImage: "shippingbox.fill")
                .font(.headline)
                .padding(14)
                .background(PlayStyle.gold.opacity(step >= 1 ? 0.35 : 0.1), in: RoundedRectangle(cornerRadius: 12))
            Label("自分で考える", systemImage: "pencil.and.outline")
                .font(.headline)
                .padding(14)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
                .opacity(step >= 2 ? 1 : 0.4)
        }
    }

    private func card(_ text: String, color: Color, small: Bool = false) -> some View {
        Text(text)
            .font(small ? .caption.bold() : .title3.bold())
            .foregroundStyle(.black)
            .frame(width: small ? 56 : 44, height: small ? 34 : 54)
            .background(color, in: RoundedRectangle(cornerRadius: 8))
            .shadow(radius: 2, y: 1)
    }
}

/// 作り方ムービーを開くボタン
struct CourseMovieButton: View {
    var title = "作り方をムービーで見る（1 分）"
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label(title, systemImage: "play.rectangle.fill")
                .frame(maxWidth: .infinity, minHeight: PlayStyle.minTap)
        }
        .buttonStyle(.bordered)
        .tint(PlayStyle.blue)
        .sheet(isPresented: $showing) { CourseMovieView() }
    }
}

// MARK: - 例と説明

/// 例を、入力欄の中（薄い字）ではなく、上にいつも全部見えるように出す。
/// 入力欄の中の例は、長いと「…」で切れて読めないため。
struct ExampleText: View {
    var text: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Text("例").font(.caption.bold()).foregroundStyle(.black)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(PlayStyle.gold.opacity(0.6), in: Capsule())
            Text(text).font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 作る手順のページで、いつも出しておく「このページでやること」
struct PageExplainBox: View {
    var what: String
    var example: String?
    @State private var open = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { open.toggle() }
            } label: {
                HStack {
                    Label("このページでやること", systemImage: "lightbulb.fill").font(.subheadline.bold())
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption.bold())
                }
                .foregroundStyle(PlayStyle.blueText)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                Text(what).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                if let example { ExampleText(text: example) }
            }
        }
        .padding(12)
        .background(PlayStyle.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
    }
}

extension EnvironmentValues {
    /// 作る画面の中で、今の画面を別の画面に入れ替える（戻るボタンで前の謎に戻らないように）
    @Entry var replaceRoute: ((EditRoute) -> Void)? = nil
}

/// 映像をくり返し流す（音なし）
private struct LoopingVideo: UIViewRepresentable {
    var url: URL

    func makeUIView(context: Context) -> PlayerView {
        let v = PlayerView()
        let item = AVPlayerItem(url: url)
        let player = AVQueuePlayer()
        player.isMuted = true
        context.coordinator.looper = AVPlayerLooper(player: player, templateItem: item)
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspect
        player.play()
        return v
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {}

    static func dismantleUIView(_ uiView: PlayerView, coordinator: Coordinator) {
        uiView.playerLayer.player?.pause()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var looper: AVPlayerLooper?
    }

    final class PlayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

/// 作る手順のページから、その手順のムービーの場面を開く小さなボタン
struct PageMovieButton: View {
    var range: ClosedRange<Int>
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label("ムービー", systemImage: "play.circle.fill")
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PlayStyle.blue.opacity(0.12), in: Capsule())
                .foregroundStyle(PlayStyle.blueText)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("この手順をムービーで見る")
        .sheet(isPresented: $showing) { CourseMovieView(range: range) }
    }
}
