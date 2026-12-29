import AudioToolbox
import NazoCore
import Observation
import SwiftUI
import UIKit

/// 遊ぶ画面の状態（play-screens.md 3 章）。
/// 画面はこれを見て描くだけ。ボタンや指の動きはできごとをエンジンに渡すだけで、ゲームの状態を直接書き換えない。
@MainActor
@Observable
final class PlayViewModel {
    enum Phase: Equatable {
        case start
        case aligning
        case alignFailed
        case playing
        case paused
        case cleared
        case timeUp
        /// 合わない道具を使いすぎた
        case gameOver
    }

    enum Sheet: Identifiable, Equatable {
        case question(String)
        case inventory
        case hint(String?)
        case memo
        case pause
        /// 拾ったメモを読む（メモのアイテム ID）
        case note(String)

        var id: String {
            switch self {
            case .question(let q): "q:\(q)"
            case .inventory: "inventory"
            case .hint(let q): "hint:\(q ?? "")"
            case .memo: "memo"
            case .pause: "pause"
            case .note(let id): "note:\(id)"
            }
        }
    }

    enum MemoTab: String, CaseIterable, Identifiable {
        case map = "地図"
        case answers = "こたえ"
        case note = "ノート"
        var id: String { rawValue }
    }

    struct Banner: Identifiable, Equatable {
        let id = UUID()
        let text: String
    }

    struct ProgressBadge: Equatable {
        var label: String
        var current: Int
        var total: Int
    }

    let course: Course
    let engine: Engine
    let ar: ARController
    @ObservationIgnored private let store: CourseStore

    private(set) var save: SaveFile
    var state: GameState { save.state }
    private(set) var phase: Phase = .start
    var sheet: Sheet?
    /// 正解の表示を出している小問
    var correct: String?
    private(set) var banner: Banner?
    @ObservationIgnored private var bannerQueue: [String] = []
    @ObservationIgnored private var bannerTask: Task<Void, Never>?
    /// ブラックライトで謎が浮かんだ回数。変わるたびに、画面を紫に光らせる
    var uvFlash = 0
    /// 空中ペンで画面に描いた線（2D。画面の座標）
    var penStrokes: [[CGPoint]] = []
    /// 空中ペンで光を結べた（線を金色に光らせて残す）
    var penSuccess = false
    /// 描いた線を消す予約を、新しく描いたら取り消すための番号
    @ObservationIgnored private var penFadeID = 0
    /// 1 本の線の中で、もうなぞった光（同じ光で何度も使わない）
    @ObservationIgnored private var penTouched: [String] = []

    /// 空中ペンを持っているか（指で画面に線を描ける）
    var penMode: Bool { heldItem == ToolKind.airPen.itemID && !isTrial }
    /// 部屋の物に使うために持っているアイテム
    var heldItem: String?
    /// 拡声器を持っている間、声を聞く係
    let voice = VoiceListener()
    var holdsMegaphone: Bool { heldItem == ToolKind.megaphone.itemID }
    /// 声を聞いてよいとき：拡声器を持って遊んでいる間だけ（シートを開いた・一時停止・閉じたときは聞かない）
    var wantsVoice: Bool {
        holdsMegaphone && phase == .playing && sheet == nil && correct == nil && !stopped && !isTrial
    }
    var newItemDot = false
    /// 地図のシートで開いているページ
    var memoTab: MemoTab = .map
    /// ノートの上に出しておく謎
    var noteQuestion: String?
    /// 暗号の紙に書きこんだもの（数独の数字・迷路の色）。遊んでいる間だけ覚える
    var puzzleMarks: [String: [Int: Int]] = [:]
    /// 問題に書きこんだもの（謎の ID → 絵）。はじめて使うときに読む
    @ObservationIgnored private lazy var cardNotes = store.cardNotes(course.id)
    /// 仕掛けで謎が出た時刻。出したタップで、そのままカードまで開いてしまわないように
    @ObservationIgnored private var revealedAt = Date.distantPast
    /// まちがえるたびに増える（謎カードを揺らす）
    private(set) var wrongCount = 0
    private(set) var progressBadges: [String: ProgressBadge] = [:]
    private(set) var alignProgress: Double = 0
    private(set) var alignSeconds: Double = 0
    var saveError: String?

    // 試しモード（AR が動かない端末・シミュレーター）
    var isTrial: Bool { !ar.isSupported }
    var trialLookingAt: String?
    var trialPeeking: String?
    var trialPinching = false
    @ObservationIgnored private var trialRubCounts: [String: Int] = [:]

    @ObservationIgnored private var clockTask: Task<Void, Never>?
    @ObservationIgnored private var alignTask: Task<Void, Never>?

    init(course: Course, store: CourseStore, ar: ARController) {
        // 前に作ったコースでも、空中ペン（いつでも使える道具）を持って始められるように
        var course = course
        course.refreshTools()
        self.course = course
        self.store = store
        self.ar = ar
        engine = Engine(course: course)
        save = SaveFile(state: .initial(for: course, startedAt: Date()))
        voice.expectedWords = { [weak self] in self.map { $0.engine.spokenWords(in: $0.state) } ?? [] }
        voice.onHeard = { [weak self] texts in
            guard let self, self.wantsVoice, self.engine.hears(texts, in: self.state) else { return false }
            self.speak(texts)
            return true
        }
    }

    var hasSave: Bool { store.hasSave(course.id) }
    var snapshot: UIImage? { store.snapshot(course.id) }

    // MARK: 始める

    /// スタートを押した。resume なら途中保存から続ける
    func begin(resume: Bool) {
        if resume, let s = store.loadSave(course.id) {
            save = s
        } else {
            if resume { enqueueBanner("続きが読めなかったので最初から始めます") }
            clearRecords()
        }
        correct = nil
        heldItem = nil
        progressBadges = [:]
        ar.mode = .play
        ar.onEvent = { [weak self] event, sensors in self?.send(event, sensors: sensors) }
        ar.onTapPlace = { [weak self] place in self?.tapped(place) }
        startAlign(useMap: !ar.isRunning || ar.placedIDs.isEmpty)
        startClock()
    }

    /// 途中保存とノートを消して、最初の状態にする
    private func clearRecords() {
        store.deleteSave(course.id)
        store.deleteNote(course.id)
        cardNotes = [:]
        noteQuestion = nil
        puzzleMarks = [:]
        memoTab = .map
        save = SaveFile(state: .initial(for: course, startedAt: Date()))
    }

    /// 位置合わせ（画面2）。同じ状態のまま渡されたときは 1 秒だけ出してすぐ始める
    func startAlign(useMap: Bool) {
        phase = .aligning
        alignProgress = 0
        alignSeconds = 0
        ar.eventsEnabled = false
        let map = useMap ? store.worldMap(course.id) : nil
        let handedOver = !useMap
        ar.start(course: course, worldMap: map)
        alignTask?.cancel()
        alignTask = Task { @MainActor [weak self] in
            var normalFor = 0.0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self else { return }
                self.alignSeconds += 0.1
                if self.isTrial || handedOver {
                    self.alignProgress = min(1, self.alignSeconds)
                    if self.alignSeconds >= 1 { self.finishAlign(); return }
                    continue
                }
                if self.ar.tracking == .normal {
                    normalFor += 0.1
                    self.alignProgress = 1
                    if normalFor >= 1 { self.finishAlign(); return }
                } else {
                    normalFor = 0
                    self.alignProgress = min(0.9, self.alignSeconds / 30)
                }
                if self.alignSeconds >= 60 {
                    self.phase = .alignFailed
                    self.ar.setCoaching(false)
                    return
                }
            }
        }
    }

    private func finishAlign() {
        // 途中保存がゲームオーバーなら、その画面から
        if save.state.gameOver == true {
            phase = .gameOver
            ar.setCoaching(false)
            return
        }
        phase = .playing
        ar.setCoaching(false)
        if !save.started {
            save.started = true
            if !isTrial { enqueueBanner("部屋のどこかに小さな光がかくれているよ。見つけたらタップ！") }
            send(.start)
            if !engine.guides(in: state).isEmpty { enqueueBanner("地図に、あやしい うわさが 書いてあるよ。見てみよう") }
        }
        refreshAR()
    }

    private func startClock() {
        clockTask?.cancel()
        clockTask = Task { @MainActor [weak self] in
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                guard self.phase == .playing, self.sheet != .pause else { continue }
                self.save.elapsed += 1
                tick += 1
                if let limit = self.course.timeLimitSec, !self.save.timeUp, self.save.elapsed >= Double(limit) {
                    self.save.timeUp = true
                    self.phase = .timeUp
                    self.persist()
                }
                if tick % 10 == 0 { self.persist() }
            }
        }
    }

    /// 遊ぶ画面を閉じた（このあと、シートが閉じた知らせなどで遊びを再開しない）
    private(set) var stopped = false

    func stop() {
        stopped = true
        clockTask?.cancel()
        alignTask?.cancel()
        bannerTask?.cancel()
        voice.stop()
        ar.eventsEnabled = false
        ar.onEvent = nil
        ar.onTapPlace = nil
        if phase != .cleared && save.started { persist() }
    }

    // MARK: できごと（ここ 1 か所で処理する）

    /// 何か起きたら true
    @discardableResult
    func send(_ event: GameEvent, sensors: Sensors = Sensors()) -> Bool {
        guard phase == .playing || phase == .timeUp || (phase == .aligning && event == .start) else { return false }
        var s = sensors
        s.elapsed = save.elapsed
        if s.lookingAt == nil { s.lookingAt = isTrial ? trialLookingAt : ar.lookingAt }
        // 1. エンジンに渡す 2. 新しい状態に置き換える 3. 結果を反映する 4. 途中保存
        let result = engine.process(event, state: save.state, sensors: s)
        let before = Set(engine.availableQuestions(in: save.state).map(\.id))
        save.state = result.state
        if engine.availableQuestions(in: save.state).contains(where: { !before.contains($0.id) }) { revealedAt = Date() }
        // 先に AR へ出してから、開く・きらきらなどの効果をかける（出てきた謎の光にも効くように）
        renderAR()
        reflect(result.outputs)
        if phase != .cleared { persist() }
        refreshAR()
        return !result.outputs.isEmpty
    }

    /// 結果ごとの反映（play-screens.md 3 章の表）
    private func reflect(_ outputs: [Output]) {
        // 線は 2D で、すぐ出す（立体の線を伸ばす待ち時間はない）
        let lineDelay = outputs.contains { if case .action(.drawLines, _, _) = $0 { true } else { false } } ? 0.8 : 0.0
        for o in outputs {
            switch o {
            case .action(let a, _, _):
                switch a {
                case .message(let text):
                    enqueueBanner(text)
                case .give(let item) where Course.isMemo(item):
                    // メモは拾ったらすぐ読めるように開く（あとで持ち物からも読める）
                    newItemDot = true
                    Task { @MainActor [weak self] in
                        try? await Task.sleep(for: .seconds(0.4))
                        if self?.sheet == nil { self?.open(.note(item)) }
                    }
                case .give(let item):
                    enqueueBanner("\(course.item(item)?.name ?? item)を手に入れた")
                    newItemDot = true
                case .openQuestion(let q):
                    // 線を描き終わってから開く
                    Task { @MainActor [weak self] in
                        try? await Task.sleep(for: .seconds(lineDelay + 0.3))
                        self?.open(.question(q))
                    }
                case .effect(let e, let place):
                    ar.playEffect(e, place: place)
                    if e == .blacklight { uvFlash += 1 }
                case .sound:
                    AudioServicesPlaySystemSound(1057)
                case .haptic(let style):
                    switch style {
                    case .light: UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
                    case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
                    }
                case .drawLines(let places, let close):
                    // 空中ペンで描いた線を金色にして残す。タップで結んだときは、光と光を 2D の線でつなぐ
                    penFadeID += 1
                    // 光が全部画面に入っていれば、手描きの線を、光と光を結ぶまっすぐな線に替える（N などの形がはっきり見えるように）
                    let seen = places.compactMap { ar.screenPoint(of: $0) }.filter { ar.isOnScreen($0) }
                    if penStrokes.isEmpty || seen.count == places.count {
                        var points = places.compactMap { ar.screenPoint(of: $0) }
                        if close, let first = points.first { points.append(first) }
                        if points.count > 1 { penStrokes = [points] }
                    }
                    withAnimation(.easeOut(duration: 0.3)) { penSuccess = true }
                    schedulePenFade(after: 10)
                    enqueueBanner("謎を置いていた場所が、光る線でつながった…")
                case .nextTurn:
                    if let t = state.currentTurn, let turn = course.turn(t) {
                        enqueueBanner("\(turn.title)へ")
                    } else {
                        enqueueBanner("大謎へ")
                    }
                case .clear:
                    phase = .cleared
                    ar.eventsEnabled = false
                    sheet = nil
                    store.deleteSave(course.id)
                default:
                    break
                }
            case .solved(let id):
                if course.turn(id) != nil {
                    sheet = nil
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    enqueueBanner("\(course.turn(id)?.title ?? "")の答え、正解！")
                } else if id != course.finale.id {
                    sheet = nil
                    correct = id
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    AudioServicesPlaySystemSound(1025)
                }
            case .answerJudged(_, let ok):
                if !ok {
                    wrongCount += 1
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                }
            case .progress(let g, let current, let total):
                if current >= total {
                    progressBadges[g] = nil
                } else {
                    progressBadges[g] = ProgressBadge(label: badgeLabel(g), current: current, total: total)
                }
            case .wrongUse(let count, let limit):
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                if count < limit {
                    enqueueBanner("合わないみたい… あと \(limit - count) 回 まちがえると ゲームオーバー")
                }
            case .gameOver:
                sheet = nil
                heldItem = nil
                phase = .gameOver
            case .chainLimitReached:
                print("連鎖が上限を超えた")
            }
        }
    }

    private func badgeLabel(_ gimmick: String) -> String {
        if gimmick == "trail:connect" { return "光をつなぐ" }
        return switch course.gimmick(gimmick)?.trigger {
        case .rub: "こする"
        case .tap: "タップ"
        case .peek: "覗く"
        case .lookAt: "見る"
        case .use: "置く"
        case .speak: "唱える"
        default: course.gimmick(gimmick)?.title ?? ""
        }
    }

    func refreshAR() {
        guard !stopped else { return }
        renderAR()
        ar.eventsEnabled = phase == .playing && sheet == nil && correct == nil
    }

    private func renderAR() {
        ar.render(questions: engine.availableQuestions(in: state), guides: engine.guides(in: state), targets: engine.targets(in: state), state: state)
    }

    private func persist() {
        if !store.writeSave(save, for: course.id) {
            saveError = store.lastError
            // シートが出ている間は知らせの窓が出ないので、お知らせでも伝える
            if sheet != nil { enqueueBanner(store.lastError ?? "保存できませんでした") }
        }
    }

    // MARK: お知らせ（3 秒で消える。続けて来たら順番に 1 つずつ）

    func enqueueBanner(_ text: String) {
        bannerQueue.append(text)
        if bannerTask == nil { showNextBanner() }
    }

    private func showNextBanner() {
        guard !bannerQueue.isEmpty else {
            banner = nil
            bannerTask = nil
            return
        }
        banner = Banner(text: bannerQueue.removeFirst())
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        bannerTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.showNextBanner()
        }
    }

    // MARK: シート

    /// シートは同時に 1 枚だけ。開いていれば閉じてから開く
    func open(_ s: Sheet) {
        if sheet == nil {
            sheet = s
            refreshAR()
        } else {
            sheet = nil
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(450))
                self?.sheet = s
                self?.refreshAR()
            }
        }
    }

    func sheetClosed() {
        refreshAR()
    }

    func closeCorrect() {
        correct = nil
        refreshAR()
    }

    // MARK: 操作

    /// 仮想の物をタップした。謎カードなら開く
    func tapped(_ place: String) {
        guard phase == .playing, sheet == nil, correct == nil, Date().timeIntervalSince(revealedAt) > 1 else { return }
        let here = engine.availableQuestions(in: state).filter { $0.place == place }
        // 解いた謎の光をタップして結んでいる間（場所を結ぶ）は、解いたカードを開き直さない
        let connecting = !here.isEmpty && here.allSatisfy { state.isSolved($0.id) } && engine.targets(in: state).tapGimmicks.contains(place)
        if connecting {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } else if let q = here.first(where: { !state.isSolved($0.id) }) ?? here.first {
            ar.openedCard = place
            open(.question(q.id))
        } else if banner == nil {
            // 仕掛けの場所：なぞめいたことばだけ伝える（やり方はヒントで）
            if let g = engine.guides(in: state).first(where: { $0.place == place }) {
                enqueueBanner(g.text)
            } else if state.visible.contains(where: { $0.action == .show(place: place, what: .model("chest")) }) {
                enqueueBanner("まだ 開かないみたい")
            }
        }
    }

    // MARK: 仕掛けのヒントと、まっくらな部屋

    /// 仕掛けでかくれている謎のヒント（場所 → やり方の順）。かくれていなければ nil
    func gimmickHints(_ question: String) -> [String]? {
        guard let s = engine.mapSpots(in: state).first(where: { $0.id == question }), s.status == .gimmick else { return nil }
        let hint = s.hint.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        return [s.placeLabel.map { "場所は「\($0)」。小さな吹き出しを さがそう" }, hint].compactMap { $0 }
    }

    /// 画面を暗くするか（スイッチを押すまで、その近くだけ）
    var inDark: Bool {
        guard phase == .playing else { return false }
        guard isTrial else { return ar.inDark }
        return engine.guides(in: state).contains { g in
            g.place == trialLookingAt && state.visible.contains { $0.action == .show(place: g.place, what: .model("switch")) }
        }
    }

    // MARK: 宝石とノート

    var gems: [EarnedGem] { engine.gems(in: state) }

    var noteData: Data? { store.note(course.id) }

    func saveNote(_ data: Data) {
        if !store.writeNote(data, for: course.id), banner == nil { enqueueBanner("ノートを保存できませんでした") }
    }

    func cardNote(_ question: String) -> Data? { cardNotes[question] }

    func saveCardNote(_ data: Data, for question: String) {
        cardNotes[question] = data
        if !store.writeCardNotes(cardNotes, for: course.id), banner == nil { enqueueBanner("書きこみを保存できませんでした") }
    }

    /// 謎カードから、問題を見ながら書けるノートを開く
    func openNote(for question: String) {
        noteQuestion = question
        memoTab = .note
        open(.memo)
    }

    func answer(_ id: String, text: String) {
        // ヒントの言葉（例：つなげろ）を打ったときは、まちがいにせず、言葉のとおりにやるよう知らせる
        if !state.isSolved(id), let clue = course.turn(id)?.clue, Answers.normalize(text) == Answers.normalize(clue) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            enqueueBanner("「\(clue)」…これは答えではなく、ヒントみたいだ。言葉のとおりにやってみよう")
            sheet = nil
            return
        }
        send(.answer(id: id, text: text))
    }

    func revealHint(_ question: String) {
        save.hintsShown[question, default: 0] += 1
        send(.hintUsed(question: question))
    }

    func hintsShown(_ question: String) -> Int { save.hintsShown[question] ?? 0 }

    func showAnswer() {
        save.answersShown += 1
        persist()
    }

    /// 合わせる。何か起きたら true
    func combine(_ items: [String]) -> Bool {
        let before = state
        send(.combine(items: items))
        return state != before
    }

    /// 持っているアイテムを置き場所に使う。何か起きたら true
    @discardableResult
    func use(on place: String) -> Bool {
        guard let item = heldItem else { return false }
        let before = state
        send(.use(item: item, target: place))
        // 合わない使い方は、エンジンが数えて知らせる（3 回でゲームオーバー）
        let wrong = (state.wrongUses ?? 0) > (before.wrongUses ?? 0)
        let happened = !wrong && state != before
        if wrong {
            return false
        } else if happened {
            // 道具は使ってもなくならないので、持ったままにする（空中ペンで続けて結べるように）
            if ToolKind(itemID: item) == nil || !state.inventory.contains(item) { heldItem = nil }
        } else if ToolKind(itemID: item)?.anytime == true {
            // 空中ペンは、まちがいに数えない
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            enqueueBanner("空中に線を描いた…でも、何も起きない")
        } else {
            enqueueBanner("合わないみたい")
        }
        return happened
    }

    // MARK: 拡声器（声で唱える）

    /// 声を聞く・やめるを、今の画面に合わせる。active はアプリが前に出ているか
    func syncVoice(active: Bool) {
        if wantsVoice && active { voice.start() } else { voice.stop() }
    }

    /// 言葉を唱えた。試しモードでは、打ちこんだ文字で呼ぶ
    func speak(_ texts: [String]) {
        guard engine.hears(texts, in: state) else {
            enqueueBanner("しーん… 何も起きない")
            return
        }
        let solved = state.solved.count
        if send(.speak(texts: texts)) {
            // 叫んで謎が解けたら、拡声器をしまう（続けて叫ぶときは、また持つ）
            if state.solved.count > solved { heldItem = nil }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            // 言葉は合ったが、見ている場所などの条件が合わない
            enqueueBanner("ことばに 何かが こたえた… でも、ここでは ないみたい")
        }
    }

    // MARK: 空中ペン（指で画面に描く）

    func penBegan(at point: CGPoint) {
        penFadeID += 1
        if penSuccess {
            penSuccess = false
            penStrokes = []
        }
        penTouched = []
        penStrokes.append([point])
        penTouch(at: point)
    }

    func penMoved(to point: CGPoint) {
        // 結べたあとは、まだ指が動いていても、できた形をくずさない
        guard !penStrokes.isEmpty, !penSuccess else { return }
        penStrokes[penStrokes.count - 1].append(point)
        penTouch(at: point)
    }

    func penEnded() {
        if !penSuccess { schedulePenFade(after: 2.5) }
    }

    func clearPen() {
        penFadeID += 1
        penStrokes = []
        penSuccess = false
    }

    /// 線が光の上を通ったら、その光に空中ペンを使う（同じ線の中では 1 回だけ）
    private func penTouch(at point: CGPoint) {
        let pen = ToolKind.airPen.itemID
        guard phase == .playing, sheet == nil,
              let place = ar.place(at: point, radius: 36, now: engine.useTargets(of: pen, in: state)),
              penTouched.last != place else { return }
        penTouched.append(place)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        send(.use(item: pen, target: place))
    }

    private func schedulePenFade(after seconds: Double) {
        penFadeID += 1
        let id = penFadeID
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, self.penFadeID == id else { return }
            withAnimation(.easeOut(duration: 0.8)) {
                self.penStrokes = []
                self.penSuccess = false
            }
        }
    }

    func drop(at point: CGPoint) {
        guard let item = heldItem else { return }
        if let place = ar.place(at: point, radius: 80, now: engine.useTargets(of: item, in: state)) {
            use(on: place)
        } else {
            enqueueBanner("使いたい物を映してね")
        }
    }

    func pause() {
        phase = .paused
        open(.pause)
    }

    func resume() {
        sheet = nil
        guard !stopped else { return }
        phase = .playing
        refreshAR()
    }

    func realign() {
        sheet = nil
        startAlign(useMap: true)
    }

    func restart() {
        sheet = nil
        clearRecords()
        correct = nil
        heldItem = nil
        progressBadges = [:]
        ar.eventsEnabled = false
        phase = .start
        refreshAR()
    }

    func continueAfterTimeUp() {
        phase = .playing
        refreshAR()
    }

    // MARK: 画面に出す値

    var currentTurn: Turn? {
        state.currentTurn.flatMap { course.turn($0) }
    }

    /// メモに出すターン（大謎の段階なら最後のターン）
    var memoTurn: Turn? { currentTurn ?? course.turns.last }

    var turnLabel: String {
        state.currentTurn.flatMap { course.turn($0)?.title } ?? "大謎"
    }

    var remainingText: String {
        if let limit = course.timeLimitSec { return formatTime(Double(limit) - save.elapsed) }
        return formatTime(save.elapsed)
    }

    var remainingSeconds: Double? {
        course.timeLimitSec.map { Double($0) - save.elapsed }
    }

    /// 謎カードに出す小問（ターンの答えはターンから作る）
    func displayQuestion(_ id: String) -> Question? {
        if let q = course.question(id) { return q }
        guard let t = course.turn(id) else { return nil }
        let texts = t.sheetTexts
        let text = [texts.above, texts.below].filter { !$0.isEmpty }.joined(separator: "\n")
        return Question(id: t.id, title: "\(t.title)の答え", prompt: Prompt(text: text),
                        answers: t.answers, hints: [])
    }

    /// ターンの問題用紙のマス。文字を取り出せないターンでは nil（ふつうのカードを出す）
    func answerSheet(_ id: String) -> AnswerSheet? {
        course.turn(id).flatMap { AnswerSheet(turn: $0) }
    }

    /// 今のターンの問題用紙（遊ぶ画面のボタンから開く）
    var currentPaper: Turn? { currentTurn.flatMap { answerSheet($0.id) == nil ? nil : $0 } }

    /// 問題用紙のボタンに付ける吹き出し。はじめて開くまでと、答えが全部そろってマスをうめるまでの間だけ出す
    var paperTip: String? {
        guard let turn = currentPaper else { return nil }
        if turn.questions.allSatisfy({ state.isSolved($0.id) }) {
            return answerSheet(turn.id)?.row(entries: sheetEntries(turn.id)) == nil ? "答えが全部そろった！ この紙をうめよう" : nil
        }
        return save.sheetsSeen?.contains(turn.id) == true ? nil : "解いた答えは、この紙に書いていこう"
    }

    func markPaperSeen(_ turn: String) {
        guard save.sheetsSeen?.contains(turn) != true else { return }
        save.sheetsSeen = (save.sheetsSeen ?? []) + [turn]
    }

    /// 問題用紙に書いたもの
    func sheetEntries(_ turn: String) -> [String: String] { save.sheetEntries?[turn] ?? [:] }

    func setSheetEntry(_ text: String, turn: String, question: String) {
        save.sheetEntries = (save.sheetEntries ?? [:]).merging([turn: [question: text]]) { old, new in old.merging(new) { $1 } }
    }

    func isUsedInJoin(_ questionID: String) -> Bool {
        course.turns.contains { $0.join.picks.contains { $0.question == questionID } }
    }

    /// 状態欄の札（最大 2 つ）
    var statusBadges: [String] {
        var list: [String] = []
        if !(isTrial ? Set([trialPeeking].compactMap { $0 }) : ar.peeking).isEmpty { list.append("👀 覗いている") }
        if let p = magnifyPlace, let place = course.place(p) { list.append("⬆ \(place.label)を見ている") }
        list += progressBadges.values.sorted { $0.label < $1.label }.map { "\($0.label) \($0.current) / \($0.total)" }
        return Array(list.prefix(2))
    }

    /// 見ている置き場所に虫眼鏡の文字があれば、その置き場所
    var magnifyPlace: String? {
        guard let looking = isTrial ? trialLookingAt : ar.lookingAt else { return nil }
        return state.visible.contains { if case .magnify(_, looking) = $0.action { true } else { false } } ? looking : nil
    }

    var magnifyText: String? {
        guard let p = magnifyPlace else { return nil }
        for e in state.visible { if case .magnify(let t, p) = e.action { return t } }
        return nil
    }

    var showMagnifier: Bool { (isTrial ? trialPinching : ar.isPinching) && magnifyText != nil }

    var trackingMessage: String? {
        guard !isTrial, phase == .playing else { return nil }
        if case .limited(let reason) = ar.tracking {
            switch reason {
            case "特徴が少ない": return "明るい所で、模様のある物を映してね"
            case "位置を探している": return "さっき映していた場所を、もう一度映してね"
            case "準備中": return "iPhone をゆっくり左右に動かしてね"
            default: return "ゆっくり動かしてね"
            }
        }
        return nil
    }

    // MARK: 試しモードの操作（ボタンでできごとを送る）

    func trialTap(_ place: String) {
        send(.tap(target: place), sensors: Sensors(lookingAt: place))
        tapped(place)
    }

    func trialPeek(_ place: String) {
        trialPeeking = trialPeeking == place ? nil : place
        if trialPeeking != nil { send(.peek(target: place)) }
    }

    func trialRub(_ place: String) {
        trialRubCounts[place, default: 0] += 1
        send(.rub(target: place, count: trialRubCounts[place]!), sensors: Sensors(lookingAt: place))
    }

    func trialLook(_ place: String) {
        trialLookingAt = trialLookingAt == place ? nil : place
        if trialLookingAt != nil {
            for s in stride(from: 0.5, through: 3, by: 0.5) {
                send(.lookAt(target: place, seconds: s), sensors: Sensors(lookingAt: place))
            }
        }
    }

    func trialPinch(_ place: String) {
        trialLookingAt = place
        trialPinching = true
        send(.pinch(target: place), sensors: Sensors(lookingAt: place))
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            self?.trialPinching = false
            if self?.trialLookingAt == place { self?.trialLookingAt = nil }
        }
    }

    func trialApproach(_ place: String) {
        send(.approach(target: place, distance: 0.3), sensors: Sensors(distances: [place: 0.3]))
    }

    func trialShake() {
        send(.shake)
    }
}
