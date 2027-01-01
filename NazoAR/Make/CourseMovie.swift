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
    /// 作る側・遊ぶ側が切りかわったときに、大きく出す札
    @State private var flash: MovieSide?
    /// 映像を画面いっぱいで見ている
    @State private var fullVideo: URL?
    /// 区切りのある映像で、いま流れている位置（秒）
    @State private var videoTime: Double = 0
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

            let side = side(of: s)
            let video = videoURL(s)
            VStack(spacing: video == nil ? 14 : 8) {
                // いちばん目立つ所に、どちらの画面かを大きく
                sideBar(s, current: side)
                Text(s.title)
                    .font(video == nil ? .title3.bold() : .headline)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .id("title\(scene)")
                    .transition(.opacity)
                Group {
                    if phase == 0, let m = s.make {
                        if let video = MovieScene.url(m.video) {
                            LoopingVideo(url: video).id(video)
                        } else {
                            MakeStage(make: m, step: step)
                        }
                    } else if let video = videoURL(s) {
                        // 実際の映像があれば、それを流す（くり返し）
                        LoopingVideo(url: video, onTime: timeHandler(s)).id(video)
                    } else {
                        MovieStage(scene: scene, step: step)
                    }
                }
                    .frame(maxWidth: .infinity)
                    // 画面を撮った映像は縦長なので、あいている高さをめいっぱい使う
                    .frame(minHeight: video == nil && !s.tall ? 290 : 360, maxHeight: video == nil && !s.tall ? 290 : .infinity)
                    .layoutPriority(1)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(side.color, lineWidth: 4))
                    // 切りかわったときは、まん中に大きく
                    .overlay {
                        if let flash {
                            VStack(spacing: 8) {
                                Image(systemName: flash.icon).font(.system(size: 40, weight: .bold))
                                Text("ここから").font(.subheadline.bold())
                                Text(flash.title).font(.title2.bold())
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(flash.color.opacity(0.94), in: RoundedRectangle(cornerRadius: 20))
                            .transition(.opacity)
                        }
                    }
                    // 映像は、押すと画面いっぱいで見られる
                    .overlay(alignment: .bottomTrailing) {
                        if let video {
                            Button {
                                runner?.cancel()
                                playing = false
                                fullVideo = video
                            } label: {
                                Label("大きく見る", systemImage: "arrow.up.left.and.arrow.down.right")
                                    .font(.subheadline.bold())
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(.black.opacity(0.65), in: Capsule())
                                    .foregroundStyle(.white)
                            }
                            .padding(10)
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(side.title)
                // 区切りのある映像は、いまどの手順かを下に出す
                if phase == 1, video != nil, !s.chapters.isEmpty {
                    chapterBar(s.chapters, color: side.color)
                }
                Text(phase == 0 ? s.make?.caption ?? s.caption : s.caption)
                    .font(video == nil ? .body.weight(.semibold) : .subheadline.weight(.semibold))
                    .foregroundStyle(side.color)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .id("caption\(scene)-\(phase)")
                    .transition(.opacity)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, video == nil ? 20 : 8)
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
        .background(side(of: s).color.opacity(0.10).ignoresSafeArea())
        .animation(.easeInOut(duration: 0.3), value: phase)
        .onAppear {
            scene = bounds.lowerBound
            phase = startPhase(scene)
            run()
        }
        .onDisappear { runner?.cancel() }
        .fullScreenCover(item: Binding(get: { fullVideo.map(FullVideo.init) }, set: { fullVideo = $0?.url })) { v in
            ZStack(alignment: .topTrailing) {
                Color.black.ignoresSafeArea()
                LoopingVideo(url: v.url).ignoresSafeArea(edges: .bottom)
                Button("とじる") { fullVideo = nil }
                    .font(.headline)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.white.opacity(0.9), in: Capsule())
                    .foregroundStyle(.black)
                    .padding(16)
            }
            .onDisappear {
                playing = true
                run()
            }
        }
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
    /// 今の枠に流している、撮った映像（なければ nil＝アニメ）
    private func videoURL(_ s: MovieScene) -> URL? {
        if phase == 0, let m = s.make { return MovieScene.url(m.video) }
        return s.videoURL
    }

    /// 区切りのある映像なら、再生の位置を受け取る
    private func timeHandler(_ s: MovieScene) -> (@MainActor @Sendable (Double) -> Void)? {
        guard !s.chapters.isEmpty else { return nil }
        let time = $videoTime
        return { time.wrappedValue = $0 }
    }

    /// 映像の下の「いま」の手順（名前を大きく、全部のうち何番目かを点で）
    private func chapterBar(_ chapters: [(start: Double, text: String)], color: Color) -> some View {
        let now = chapters.lastIndex { videoTime + 0.1 >= $0.start } ?? 0
        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text("いま").font(.caption.bold())
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.white.opacity(0.9), in: Capsule())
                    .foregroundStyle(color)
                Text(chapters[now].text).font(.headline)
                    .foregroundStyle(.white)
                    .contentTransition(.opacity)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(color, in: RoundedRectangle(cornerRadius: 12))
            HStack(spacing: 6) {
                ForEach(chapters.indices, id: \.self) { i in
                    Capsule().fill(i == now ? color : color.opacity(i < now ? 0.5 : 0.18))
                        .frame(height: 5)
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: now)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("いま：\(chapters[now].text)")
    }

    /// 今見せているのが、作る側か遊ぶ側か
    private func side(of s: MovieScene) -> MovieSide {
        if s.make != nil { return phase == 0 ? .make : .play }
        return s.aboutMaking ? .make : .play
    }

    /// 切りかわりの札を少しだけ出す
    private func showFlash(_ side: MovieSide) async {
        withAnimation(.easeOut(duration: 0.2)) { flash = side }
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 700 : 1100))
        withAnimation(.easeIn(duration: 0.25)) { flash = nil }
    }

    /// 上の大きな札：「あなたが作る → 遊ぶ人に見える」。今の側だけ色を付ける。押すとその側を見る
    private func sideBar(_ s: MovieScene, current: MovieSide) -> some View {
        HStack(spacing: 8) {
            sideButton(.make, on: current == .make, enabled: s.make != nil)
            Image(systemName: "arrow.right")
                .font(.title3.bold())
                .foregroundStyle(.secondary)
            sideButton(.play, on: current == .play, enabled: s.make != nil)
        }
    }

    private func sideButton(_ side: MovieSide, on: Bool, enabled: Bool) -> some View {
        Button {
            runner?.cancel()
            withAnimation(.easeInOut(duration: 0.3)) {
                phase = side == .make ? 0 : 1
                step = 0
            }
            playing = true
            run()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: side.icon).font(.title2)
                Text(side.chip).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .foregroundStyle(on ? .white : .secondary)
            .background(on ? side.color : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 16))
            .scaleEffect(on ? 1 : 0.94)
            .opacity(on ? 1 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(side.title)
        .accessibilityAddTraits(on ? .isSelected : [])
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
                    if step == 0 { await showFlash(.make) }
                    if Task.isCancelled { return }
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
                    await showFlash(.play)
                    if Task.isCancelled { return }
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
    /// 作る人に向けた場面か（作る画面の見本がない場面で、どちらの画面かを出すため）
    var aboutMaking = false
    /// 絵が大きいので、映像と同じく枠を高くする
    var tall = false
    /// 映像の中の区切り（始まる秒と、その手順の名前）。映像の下に「いま」の手順として出す
    var chapters: [(start: Double, text: String)] = []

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
        /// 作る画面の映像（movie_make_〇〇.mp4 / .mov）。nil なら見本の絵で見せる
        var video: String? = nil
    }

    /// 場面の番号（各ページから飛ぶため）
    enum Key: Int {
        /// はじめに全体（遊び方 → 作る順番）、そのあと作る手順の順（キーワード → 小問 → 置く → 文字 → 問題用紙 → 大謎）
        case overview = 0, order, keyword, solve, room, pick, paper, finale, todo, easy
    }

    static func range(_ a: Key, _ b: Key? = nil) -> ClosedRange<Int> { a.rawValue...(b ?? a).rawValue }

    static let all: [MovieScene] = [
        MovieScene(title: "まず全体：部屋が 脱出ゲームになる",
                   caption: "遊ぶ人は、はじめから最後まで こう遊びます（小問を解く → つなげろ → 空中ペンで N → 最後の謎で脱出）。",
                   steps: 5, hold: 4.5, video: "movie_overview_play",
                   chapters: [(0, "部屋を映して 謎カードを探す"), (5.5, "光を見つけて 小問1を解く"), (13.5, "小問2を解く"), (21.5, "小問3を解く"), (29.5, "小問4を解く"), (37.5, "問題用紙に書くと…つなげろ"), (44.5, "空中ペンで 小問の場所をつなぐ"), (52.5, "N の形！ アルファベットは「N」"), (56.5, "最後の謎（大謎）"), (61, "脱出成功！")]),
        MovieScene(title: "あなたが作る順番",
                   caption: "あなたは、ゴールのキーワードを先に決めて、そこから小問を作っていきます。この順で 1 つずつ見ていきます。",
                   steps: 6, hold: 6, aboutMaking: true, tall: true),
        MovieScene(title: "① 先にキーワードを決める",
                   caption: "遊ぶ人が文字を並べると、キーワードが出てきます。",
                   steps: 3, hold: 3,
                   make: MakeSide(icon: "key.horizontal.fill", page: "このターンのキーワードを決めよう",
                                  caption: "あなたは、先にキーワードを決めます。",
                                  lines: [("キーワード", "うえみろ（上を見ろ）"), ("小問の数", "ことばの答え 4 つ"), ("できた", "キーワードが決まった！")],
                                  video: "movie_make_keyword")),
        MovieScene(title: "② 謎カード（小問）を作る",
                   caption: "遊ぶ人は、見つけた謎カード（小問）を解きます。",
                   steps: 4, hold: 2.5, video: "movie_solve",
                   make: MakeSide(icon: "questionmark.bubble.fill", page: "問題と答えを書こう",
                                  caption: "あなたは「問題と答えを書こう」で、問題と正解を入れます。",
                                  lines: [("① 問題", "未来への のぞみ を ひらがな 3 文字で"), ("② 答えの種類", "ことば"), ("③ 正解", "きぼう")],
                                  video: "movie_make_question")),
        MovieScene(title: "③ 部屋に置く",
                   caption: "遊ぶ人は、スマホで部屋を映して、置いた謎カードを探します。",
                   steps: 3, hold: 2.5, video: "movie_room",
                   make: MakeSide(icon: "mappin.and.ellipse", page: "置きたい所までスマホを持っていこう",
                                  caption: "あなたは、置きたい所までスマホを持っていき「ここに置く」を押すだけ。",
                                  lines: [("スマホ", "机の上まで持っていく"), ("ボタン", "「ここに置く」（スマホの位置）"), ("できた", "置けた！")],
                                  video: "movie_make_place")),
        MovieScene(title: "④ 答えから 1 文字ずつ取り出す",
                   caption: "遊ぶ人は、小問の答えから 1 文字ずつ取り出します。",
                   steps: 4, hold: 2.5,
                   make: MakeSide(icon: "link", page: "問題と答えを書こう",
                                  caption: "あなたは何もしなくて OK。キーワードの文字が入った答えにすれば、取り出す文字は自動で決まります。",
                                  lines: [("小問 A の答え", "き ぼ ［う］"), ("小問 B の答え", "［え］ん ぴ つ"), ("小問 C の答え", "か が ［み］"), ("小問 D の答え", "き い ［ろ］")])),
        MovieScene(title: "⑤ 問題用紙にまとめる",
                   caption: "遊ぶ人は、問題用紙のマスに答えを書いて、ターンの答えを出します。",
                   steps: 4, hold: 3, video: "movie_paper",
                   make: MakeSide(icon: "doc.text.fill", page: "ターンのまとめ（問題用紙）を作ろう",
                                  caption: "あなたは、ターンの答えを入れるだけ。紙は自動でできます。",
                                  lines: [("紙のマス", "小問の答えから自動でできる"), ("見本", "遊ぶ人に見える紙を確かめる"), ("ターンの答え", "てんじょう")],
                                  video: "movie_make_paper")),
        MovieScene(title: "⑥ 最後の謎（大謎）で脱出！",
                   caption: "遊ぶ人は、最後の謎（大謎）を解いて脱出！",
                   steps: 3, hold: 2.5, video: "movie_finale",
                   make: MakeSide(icon: "flag.checkered", page: "最後の謎：問題と答えを書こう",
                                  caption: "あなたは、最後の謎の問題と答えを入れます。",
                                  lines: [("① 問題", "これまでの答えを つなげると？"), ("③ 正解", "だっしゅつ"), ("置く", "部屋のどこかに置く")],
                                  video: "movie_make_finale")),
        MovieScene(title: "あなたがやること",
                   caption: "あなたは、画面の案内どおり上から進めるだけ。わからない言葉は右上の「？」。",
                   steps: 5, hold: 3, aboutMaking: true),
        MovieScene(title: "めんどうなら「おまかせ」",
                   caption: "「おまかせ」なら謎は用意済み。部屋に置くだけで遊べます。",
                   steps: 2, hold: 3, aboutMaking: true),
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
        switch MovieScene.Key(rawValue: scene) ?? .easy {
        case .overview: overview
        case .order: order
        case .keyword: keyword
        case .solve: solve
        case .room: room
        case .pick: pick
        case .paper: paper
        case .finale: finale
        case .todo: todo
        case .easy: easy
        }
    }

    // 全体：遊ぶ人の流れ
    private var overview: some View {
        flow([("magnifyingglass", "部屋で 謎カードを探す"),
              ("questionmark.bubble.fill", "謎カード（小問）を解く"),
              ("key.horizontal.fill", "答えの文字を並べて キーワード"),
              ("doc.text.fill", "問題用紙で ターンの答え"),
              ("door.left.hand.open", "最後の謎を解いて 脱出！")],
             color: MovieSide.play.color)
    }

    // 全体：作る順番（このあとの場面と同じ番号）
    private var order: some View {
        // 手順の名前・あなたがやること・例。自動の手順は「自動」の札
        let items: [(icon: String, title: String, detail: String, auto: Bool)] = [
            ("key.horizontal.fill", "① キーワードを決める", "ゴールの言葉を先に決める（例：うえみろ）", false),
            ("questionmark.bubble.fill", "② 小問を作る", "答えにキーワードの文字を 1 つずつ入れる（例：きぼう の「う」）", false),
            ("mappin.and.ellipse", "③ 部屋に置く", "置きたい所までスマホを持っていき「ここに置く」", false),
            ("link", "④ 文字の取り出し", "どの答えの何文字目かは、アプリが決める", true),
            ("doc.text.fill", "⑤ 問題用紙", "紙は自動。ターンの答えを入れるだけ（例：てんじょう）", false),
            ("flag.checkered", "⑥ 最後の謎", "問題と答えを書いて、部屋に置く（例：だっしゅつ）", false),
        ]
        let color = MovieSide.make.color
        return ScrollView {
            VStack(spacing: 4) {
                ForEach(items.indices, id: \.self) { i in
                    let on = step > i
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: items[i].icon)
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(on ? (items[i].auto ? PlayStyle.green : color) : Color.secondary.opacity(0.3), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(items[i].title).font(.subheadline.bold())
                                Text(items[i].auto ? "自動" : "あなた")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background((items[i].auto ? PlayStyle.green : color).opacity(0.15), in: Capsule())
                                    .foregroundStyle(items[i].auto ? PlayStyle.green : color)
                            }
                            Text(items[i].detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                    .opacity(on ? 1 : 0.3)
                    .scaleEffect(step == i + 1 ? 1.02 : 1)
                }
            }
            .padding(8)
        }
        .scrollIndicators(.hidden)
    }

    /// 上から順に出てくる、矢印でつないだ流れ
    private func flow(_ items: [(icon: String, text: String)], color: Color) -> some View {
        VStack(spacing: 2) {
            ForEach(items.indices, id: \.self) { i in
                if i > 0 {
                    Image(systemName: "arrow.down")
                        .font(.caption2.bold())
                        .foregroundStyle(color.opacity(step > i ? 0.8 : 0.2))
                }
                HStack(spacing: 10) {
                    Image(systemName: items[i].icon)
                        .font(.body.bold())
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(step > i ? color : Color.secondary.opacity(0.3), in: Circle())
                    Text(items[i].text).font(.subheadline.bold())
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .frame(width: 280)
                .background(Color(.systemBackground).opacity(step > i ? 1 : 0.4), in: RoundedRectangle(cornerRadius: 10))
                .opacity(step > i ? 1 : 0.35)
                .scaleEffect(step == i + 1 ? 1.04 : 1)
            }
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

/// 画面いっぱいで見る映像
private struct FullVideo: Identifiable {
    let url: URL
    var id: URL { url }
}

/// ムービーで見せているのが、作る人（あなた）の画面か、遊ぶ人の画面か
enum MovieSide {
    case make, play

    var title: String { self == .make ? "作る人（あなた）の画面" : "遊ぶ人の画面" }
    var chip: String { self == .make ? "あなたが作る" : "遊ぶ人に見える" }
    var icon: String { self == .make ? "hammer.fill" : "gamecontroller.fill" }
    var color: Color { self == .make ? PlayStyle.blue : PlayStyle.green }
}

/// 映像をくり返し流す（音なし）
private struct LoopingVideo: UIViewRepresentable {
    var url: URL
    /// 再生している位置（秒）を知らせる
    var onTime: (@MainActor @Sendable (Double) -> Void)? = nil

    func makeUIView(context: Context) -> PlayerView {
        let v = PlayerView()
        let item = AVPlayerItem(url: url)
        let player = AVQueuePlayer()
        player.isMuted = true
        context.coordinator.looper = AVPlayerLooper(player: player, templateItem: item)
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspect
        if let onTime {
            context.coordinator.observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 4), queue: .main) { t in
                MainActor.assumeIsolated { onTime(t.seconds) }
            }
        }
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
        var observer: Any?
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
