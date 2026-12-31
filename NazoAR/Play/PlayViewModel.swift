import AudioToolbox
import NazoCore
import simd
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
        /// 写真の一覧（カメラモードの小さな絵から）
        case photos
        /// ふしぎな時計を合わせる（仕掛けの ID）
        case clock(String)
        /// 部屋の時刻を変える
        case roomClock

        var id: String {
            switch self {
            case .question(let q): "q:\(q)"
            case .inventory: "inventory"
            case .hint(let q): "hint:\(q ?? "")"
            case .memo: "memo"
            case .pause: "pause"
            case .note(let id): "note:\(id)"
            case .photos: "photos"
            case .clock(let id): "clock:\(id)"
            case .roomClock: "roomClock"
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
    /// 「次にやること」のポップアップ（出していなければ nil）
    private(set) var nextPopup: Banner?
    /// 地図のボタンに「次やることは地図で確認できるよ」の吹き出しを付けているか
    private(set) var showMapTip = false
    /// もう知らせた「次にやること」（同じことを何度も出さないため）
    @ObservationIgnored private var announcedStep: String?
    @ObservationIgnored private var nextStepTask: Task<Void, Never>?
    @ObservationIgnored private var nextHideTask: Task<Void, Never>?
    /// 「時計を操作して…」のポップアップ（時間で変わる部屋で、まだ時計を使っていないときだけ）
    private(set) var clockPopup: Banner?
    @ObservationIgnored private var clockGuideTask: Task<Void, Never>?
    /// 仕掛けをその場で試しているだけか（次にやることは案内しない）
    @ObservationIgnored private let isGimmickTry: Bool
    /// ブラックライトで謎が浮かんだ回数。変わるたびに、画面を紫に光らせる
    var uvFlash = 0
    /// 空中ペンで描いた線。部屋の中の位置で覚え、画面には毎回 2D で描き直す（スマホを動かしても、描いた所に残る）
    var penStrokes: [[SIMD3<Float>]] = []
    /// 今描いている線の深さ（カメラから m）
    @ObservationIgnored private var penDepth: Float = 1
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
    /// 開いて見ている紙（小問・大謎・ターンの問題用紙）の ID。持っている道具は、この紙に効く
    var openPaper: String? {
        switch sheet {
        case .question(let id): id
        case .memo where memoTab == .answers: currentPaper?.id
        default: nil
        }
    }
    /// 声を聞いてよいとき：拡声器を持って、部屋か紙を見ている間だけ（ほかのシート・一時停止・閉じたときは聞かない）
    var wantsVoice: Bool {
        holdsMegaphone && phase == .playing && (sheet == nil || openPaper != nil) && correct == nil && !cameraMode && !stopped && !isTrial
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

    // カメラ（画面17〜20）
    /// カメラモード中（操作バーの代わりにシャッターを出す。部屋の物のタップは反応しない）
    private(set) var cameraMode = false
    /// シャッターを押した回数（画面を白く光らせる）
    private(set) var shutterFlash = 0
    /// そろった写真（画面20 を出している間）
    var alignedPhoto: String?
    /// 30 枚になったので、古い写真を消すか聞いている
    var askPhotoLimit = false
    /// 写真の一覧から「合成台に置く」を押した写真（持ち物のシートを開いたら台に置く）
    var pendingTablePhoto: String?
    /// 撮っている途中（画像にしている間は、続けて押せない）
    private(set) var takingPhoto = false
    /// 閉じ込めた・放したの表示（画面21）
    var captureShow: CaptureShow?

    struct CaptureShow: Equatable, Identifiable {
        let id = UUID()
        var thing: String
        var released: Bool
    }

    // 試しモード（AR が動かない端末・シミュレーター）
    var isTrial: Bool { !ar.isSupported }
    var trialLookingAt: String?
    var trialPeeking: String?
    var trialPinching = false
    @ObservationIgnored private var trialRubCounts: [String: Int] = [:]

    @ObservationIgnored private var clockTask: Task<Void, Never>?
    @ObservationIgnored private var alignTask: Task<Void, Never>?

    /// 物の絵などの画像を読むコース（その場で試すときは、元のコースの画像を使う）
    @ObservationIgnored let imageCourseID: String

    init(course: Course, store: CourseStore, ar: ARController, imageCourseID: String? = nil) {
        self.imageCourseID = imageCourseID ?? course.id
        isGimmickTry = imageCourseID != nil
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
        let id = self.imageCourseID
        ar.alignImageLoader = { [weak store] name in store?.image(id, name) }
        ar.elapsedProvider = { [weak self] in self?.preciseElapsed ?? 0 }
    }

    /// 1 秒より細かい経過秒（物の動き・視線に使う）
    var preciseElapsed: Double {
        save.elapsed + (phase == .playing && sheet != .pause ? secondsSinceTick : 0)
    }

    /// 視線の判定と物の動きのために、スマホの向きを送るか（物か視線の部品があるときだけ）
    private var needsPose: Bool {
        if !course.allThings.isEmpty { return true }
        return course.gimmicks.contains { g in
            ["gazeStart", "gazeEnd", "unwatched"].contains(g.trigger.kind)
                || g.conditions.contains { ["looking", "outOfView", "facing"].contains($0.kind) }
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
        resetNextStep()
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
        store.deletePhotos(course.id)
        cameraMode = false
        alignedPhoto = nil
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
                self.lastTick = Date()
                tick += 1
                if let limit = self.course.timeLimitSec, !self.save.timeUp, self.save.elapsed >= Double(limit) {
                    self.save.timeUp = true
                    self.phase = .timeUp
                    self.persist()
                }
                if self.engine.hasDueTimer(in: self.state, elapsed: self.save.elapsed) { self.send(.tick) }
                if tick % 10 == 0 { self.persist() }
            }
        }
        // 視線（M8）：1 秒に ★5 回、スマホの位置と向きを送る
        poseTask?.cancel()
        guard needsPose else { return }
        poseTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard let self else { return }
                guard self.phase == .playing, self.sheet != .pause else { continue }
                if let pose = self.ar.currentPose() {                } else if let pose = self.ar.currentPose() {
                    self.send(.pose(pose))
                }
            }
        }
    }
    @ObservationIgnored private var poseTask: Task<Void, Never>?

    /// 遊ぶ画面を閉じた（このあと、シートが閉じた知らせなどで遊びを再開しない）
    private(set) var stopped = false

    func stop() {
        stopped = true
        clockTask?.cancel()
        poseTask?.cancel()
        alignTask?.cancel()
        bannerTask?.cancel()
        resetNextStep()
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
        s.elapsed = preciseElapsed
        // 紙を開いている間の声は、紙に向けたもの。後ろの部屋の物には届かない
        let toPaper = openPaper != nil && event.kind == "speak"
        if s.lookingAt == nil, !toPaper { s.lookingAt = isTrial ? trialLookingAt : ar.lookingAt }
        // 1. エンジンに渡す 2. 新しい状態に置き換える 3. 結果を反映する 4. 途中保存
        let result = engine.process(event, state: save.state, sensors: s)
        // スマホの向き（1 秒に 5 回）は、何も起きなければ覚えるだけ（保存も描き直しもしない）
        if case .pose = event, result.outputs.isEmpty {
            save.state = result.state
            return false
        }
        let before = Set(engine.availableQuestions(in: save.state).map(\.id))
        let oldState = save.state
        save.state = result.state
        if engine.availableQuestions(in: save.state).contains(where: { !before.contains($0.id) }) { revealedAt = Date() }
        // 先に AR へ出してから、開く・きらきらなどの効果をかける（出てきた謎の光にも効くように）
        renderAR()
        reflect(result.outputs, before: oldState)
        if phase != .cleared { persist() }
        refreshAR()
        return !result.outputs.isEmpty
    }

    /// 結果ごとの反映（play-screens.md 3 章の表）
    private func reflect(_ outputs: [Output], before old: GameState) {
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
                case .clue(let q, _):
                    // カードを開いていれば、その中で増えるのが見える
                    if sheet != .question(q) { enqueueBanner("「\(course.question(q)?.title ?? "")」の 手がかりが 1つ ふえた") }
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
                    // 光が全部あれば、手描きの線を、光と光を結ぶまっすぐな線に替える（N などの形がはっきり見えるように）
                    let lights = places.compactMap { ar.worldPosition(of: $0) }
                    if penStrokes.isEmpty || lights.count == places.count {
                        var points = lights
                        if close, let first = points.first { points.append(first) }
                        if points.count > 1 { penStrokes = [points] }
                    }
                    withAnimation(.easeOut(duration: 0.3)) { penSuccess = true }
                    schedulePenFade(after: 12)
                    enqueueBanner("謎を置いていた場所が、光る線でつながった…")
                case .nextTurn:
                    if let t = state.currentTurn, let turn = course.turn(t) {
                        enqueueBanner("\(turn.title)へ")
                    } else {
                        enqueueBanner("大謎へ")
                    }
                case .capture:
                    // 前は部屋にいて、今は写真の中にいる物
                    if let t = course.allThings.first(where: { old.thing($0.id, in: course)?.capturedIn == nil && state.thing($0.id, in: course)?.capturedIn != nil }) {
                        showCapture(t.id, released: false)
                    }
                case .release:
                    // 前は写真の中にいて、今は部屋に戻った物
                    if let t = course.allThings.first(where: { old.thing($0.id, in: course)?.capturedIn != nil && state.thing($0.id, in: course)?.capturedIn == nil }) {
                        showCapture(t.id, released: true)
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
        ar.eventsEnabled = phase == .playing && sheet == nil && correct == nil && !cameraMode
        // 決めた秒で消える文字は、秒が来たら表示から外す（エンジンも次のできごとで外す）
        scheduleTextExpiry()
        announceNextStep()
    }

    @ObservationIgnored private var expiryTask: Task<Void, Never>?

    private func scheduleTextExpiry() {
        guard let next = save.state.visible.compactMap(\.until).min() else { return }
        expiryTask?.cancel()
        expiryTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self else { return }
                if self.save.elapsed + self.secondsSinceTick >= next {
                    let now = self.save.elapsed + self.secondsSinceTick
                    self.save.state.visible.removeAll { $0.until.map { $0 <= now } ?? false }
                    self.renderAR()
                    self.scheduleTextExpiry()
                    return
                }
            }
        }
    }

    /// 時計の 1 秒の中で、どれだけ進んだか（3 秒で消す文字を、なるべく 3 秒で消すため）
    private var secondsSinceTick: Double {
        min(1, Date().timeIntervalSince(lastTick))
    }
    @ObservationIgnored private var lastTick = Date()

    private func renderAR() {
        ar.render(questions: engine.availableQuestions(in: state), guides: engine.guides(in: state), props: engine.props(in: state), targets: engine.targets(in: state), state: state)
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

    // MARK: 次にやること（ポップアップと、地図のボタンの吹き出し）

    /// 次にやることの文。ポップアップと地図の上に、同じ文を出す
    var nextStepText: String? {
        guard let step = engine.nextStep(in: state) else { return nil }
        let first = state.solved.isEmpty
        switch step.kind {
        case .question:
            // もう見つけてカードを開いた謎は、探すのではなく解く
            let found = step.status == .open && state.times?[step.id] != nil
            return "\(first ? "まずは" : "次は")「\(step.title)」を\(found ? "解こう" : "探そう")！"
        case .gate:
            let turn = course.turn(step.id)?.title ?? ""
            return answerSheet(step.id) == nil ? "次は「\(turn)」の答えを入れよう！" : "次は「\(turn)」の問題用紙をうめよう！"
        case .finale:
            return "いよいよ最後！「\(step.title)」に挑戦しよう！"
        }
    }

    /// 部屋の画面に何もかぶさっていないか（かぶさっている間は出さず、閉じてから出す）
    private var canAnnounce: Bool {
        !stopped && phase == .playing && sheet == nil && correct == nil && !cameraMode && alignedPhoto == nil && captureShow == nil
    }

    /// 次にやることが変わっていたら、1 回だけ知らせる
    private func announceNextStep() {
        guard !isGimmickTry, canAnnounce, let step = engine.nextStep(in: state), step.id != announcedStep else { return }
        nextStepTask?.cancel()
        nextStepTask = Task { @MainActor [weak self] in
            // すぐ次のシートが開くことがあるので、少し待ってから確かめ直す
            try? await Task.sleep(for: .seconds(0.7))
            guard !Task.isCancelled, let self, self.canAnnounce,
                  let step = self.engine.nextStep(in: self.state), step.id != self.announcedStep,
                  let text = self.nextStepText else { return }
            self.announcedStep = step.id
            self.nextPopup = Banner(text: text)
            // 問題用紙のボタンにも吹き出しが出るときは、そちらに任せる
            self.showMapTip = step.kind != .gate || self.paperTip == nil
            UIAccessibility.post(notification: .announcement, argument: text)
            self.nextHideTask?.cancel()
            self.nextHideTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled else { return }
                self?.nextPopup = nil
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled else { return }
                self?.showMapTip = false
            }
            self.guideClock()
        }
    }

    func closeNextPopup() { nextPopup = nil }

    // MARK: 時計のボタン（時間で変わる部屋）

    /// 遊ぶ画面に時計のボタンを出すか
    var showsClockButton: Bool { roomHour != nil && state.has(ToolKind.clock.itemID) }

    func openRoomClock() {
        clockPopup = nil
        open(.roomClock)
    }

    /// 時計をまだ 1 回も使っていなければ、「次にやること」が消えたあとに、時計を使うよう知らせる
    private func guideClock() {
        clockGuideTask?.cancel()
        clockPopup = nil
        clockGuideTask = Task { @MainActor [weak self] in
            // ほかの表示やシートが閉じるのを待つ
            while true {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled, let self, self.showsClockButton, self.state.roomHour == nil else { return }
                if self.canAnnounce, self.nextPopup == nil, self.heldItem == nil { break }
            }
            let text = "時計を操作して、時間を変えてみよう！"
            self?.clockPopup = Banner(text: text)
            UIAccessibility.post(notification: .announcement, argument: text)
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.clockPopup = nil
        }
    }

    private func resetNextStep() {
        nextStepTask?.cancel()
        nextHideTask?.cancel()
        clockGuideTask?.cancel()
        clockPopup = nil
        announcedStep = nil
        nextPopup = nil
        showMapTip = false
    }

    // MARK: シート

    /// シートは同時に 1 枚だけ。開いていれば閉じてから開く
    func open(_ s: Sheet) {
        // 謎カードをはじめて開いた時刻を、エンジンが覚える（じわじわ手がかりは、ここから時間を測る）
        if case .question(let id) = s, state.times?[id] == nil { send(.opened(question: id)) }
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
        guard phase == .playing, sheet == nil, correct == nil, !cameraMode, Date().timeIntervalSince(revealedAt) > 1 else { return }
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
                if engine.waitsForTime(at: place, in: state) { enqueueBanner("いまの 時間では、何も 起きないみたい…") }
            } else if let prop = engine.props(in: state).first(where: { $0.place == place }) {
                enqueueBanner(prop.text.isEmpty ? "\(prop.emoji) \(prop.name)" : prop.text)
            } else if state.visible.contains(where: { $0.action == .show(place: place, what: .model("chest")) }) {
                enqueueBanner("まだ 開かないみたい")
            } else if engine.isClockPlace(place) {
                enqueueBanner("まだ 何も 起きないみたい")
            }
        }
    }

    // MARK: 仕掛けのヒント

    /// 仕掛けでかくれている謎のヒント（場所 → かけらを合成台に置くこと → やり方の順）。かくれていなければ nil
    func gimmickHints(_ question: String) -> [String]? {
        guard let s = engine.mapSpots(in: state).first(where: { $0.id == question }), s.status == .gimmick else { return nil }
        let hint = s.hint.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        return [s.placeLabel.map { "場所は「\($0)」。小さな吹き出しを さがそう" }, engine.combineHint(for: question), hint].compactMap { $0 }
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
        openMemo(.note)
    }

    /// 地図・こたえ・ノートのどれかを、そのページから開く
    func openMemo(_ tab: MemoTab) {
        memoTab = tab
        if tab == .map {
            nextPopup = nil
            showMapTip = false
        }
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

    /// 合わせる（アイテムと写真）。何か起きたら true
    func combine(_ items: [String], photos: [String] = []) -> Bool {
        let before = state
        send(.combine(items: items, photos: photos))
        return state != before
    }

    // MARK: カメラ（画面17〜20）

    var hasCamera: Bool { state.has(cameraItemID) }
    var photos: [PhotoRecord] { state.allPhotos }

    func enterCamera() {
        guard hasCamera else { return }
        heldItem = nil
        cameraMode = true
        sheet = nil
        refreshAR()
    }

    func exitCamera() {
        cameraMode = false
        zoom = 1
        refreshAR()
    }

    /// カメラのアップ（デジタルズーム。1〜5 倍 ★仮）
    var zoom: CGFloat = 1
    static let zoomRange: ClosedRange<CGFloat> = 1...5

    func setZoom(_ z: CGFloat) {
        zoom = min(Self.zoomRange.upperBound, max(Self.zoomRange.lowerBound, z))
    }

    /// シャッターを押せるか
    var canShoot: Bool { !takingPhoto && (isTrial || ar.canTakePhoto) }

    /// フィルムの残り（数が決まっているコースだけ）
    var filmLeft: Int? { state.filmLeft(in: course) }

    func shutter() {
        guard phase == .playing, canShoot else { return }
        if let left = filmLeft, left <= 0 {
            enqueueBanner("フィルムが もう ない")
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return
        }
        if photos.count >= maxPhotos {
            askPhotoLimit = true
            return
        }
        if isTrial {
            trialPhoto()
            return
        }
        guard var shot = ar.currentShot() else {
            enqueueBanner("ゆっくり動かしてから 撮ってね")
            return
        }
        // アップした分だけ、写る範囲（縦の画角）を狭くする。写っていた物の判定もそれに合わせる
        let zoom = self.zoom
        shot.fovDeg = 2 * atan(tan(shot.fovDeg * .pi / 360) / Double(zoom)) * 180 / .pi
        takingPhoto = true
        shutterFlash += 1
        AudioServicesPlaySystemSound(1108)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        // 撮る瞬間だけ、写真に写る物を出す（写真だけの物）・画面だけの物を隠す
        ar.capturing = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(60))
            let image = await self?.ar.snapshot()
            guard let self else { return }
            self.ar.capturing = false
            self.takingPhoto = false
            guard let image else {
                self.enqueueBanner("写真を保存できませんでした")
                return
            }
            self.record(shot, image: Self.cropCenter(image, zoom: zoom))
        }
    }

    /// 写真を開いた（大きく見た）ことをエンジンに知らせる
    func openPhoto(_ id: String, zoomed: Bool) {
        send(.openPhoto(id: id, zoomed: zoomed))
    }

    /// 写真を手に持つ（部屋の物に使う）
    func holdPhoto(_ id: String) {
        heldItem = id
        sheet = nil
        cameraMode = false
        refreshAR()
    }

    /// 持っている物が写真か
    func isPhoto(_ id: String?) -> Bool {
        guard let id else { return false }
        return state.allPhotos.contains { $0.id == id }
    }

    /// 閉じ込めた・放したの表示（画面21）
    private func showCapture(_ thing: String, released: Bool) {
        captureShow = CaptureShow(thing: thing, released: released)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let shown = captureShow?.id
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            if self?.captureShow?.id == shown { self?.captureShow = nil }
        }
    }

    /// 画面の真ん中を 1/zoom の大きさで切り出す（アップした見た目と同じ写真にする）
    private static func cropCenter(_ image: UIImage, zoom: CGFloat) -> UIImage {
        guard zoom > 1.01, let cg = image.cgImage else { return image }
        let w = CGFloat(cg.width) / zoom, h = CGFloat(cg.height) / zoom
        let rect = CGRect(x: (CGFloat(cg.width) - w) / 2, y: (CGFloat(cg.height) - h) / 2, width: w, height: h).integral
        guard let cropped = cg.cropping(to: rect) else { return image }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
    }

    /// 撮った写真をエンジンに渡し、画像を保存する
    private func record(_ shot: PhotoShot, image: UIImage?) {
        let before = Set(photos.map(\.id))
        send(.photo(shot))
        guard let photo = photos.last, !before.contains(photo.id) else { return }
        if let image, !store.writePhoto(image, photo.id, for: course.id) {
            enqueueBanner("写真を保存できませんでした")
        }
        if photo.tags.contains(where: { $0.hasPrefix("align:") }) {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            alignedPhoto = photo.id
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(2))
                if self?.alignedPhoto == photo.id { self?.alignedPhoto = nil }
            }
        } else {
            enqueueBanner("写真に のこした")
        }
    }

    /// 試しモード：見ている置き場所を、正面 1m から撮ったことにする
    private func trialPhoto() {
        guard let id = trialLookingAt, let place = course.place(id), place.transform.count == 16 else {
            enqueueBanner("試しモードでは、置き場所の［見る］を押してから撮ってね")
            return
        }
        shutterFlash += 1
        let t = place.transform
        let shot: PhotoShot
        if place.align != nil {
            shot = PhotoShot(transform: t)
        } else {
            shot = PhotoShot(position: [t[12], t[13], t[14] + 1], orientation: [0, 0, 0, 1], phoneHeight: t[13])
        }
        record(shot, image: nil)
    }

    /// 古い写真から消して撮る（30 枚のとき）
    func deleteOldestAndShoot() {
        askPhotoLimit = false
        if let oldest = photos.first { deletePhoto(oldest.id) }
        shutter()
    }

    func deletePhoto(_ id: String) {
        send(.deletePhoto(id: id))
        store.deletePhoto(course.id, id)
    }

    func photoImage(_ id: String) -> UIImage? { store.photo(course.id, id) }
    /// コースの画像（物の絵など）
    func courseImage(_ name: String) -> UIImage? { store.image(imageCourseID, name) }

    /// 写真の札（意味）を、画面に出す言葉にする
    func photoTags(_ photo: PhotoRecord) -> [String] {
        photo.tags.map { $0.hasPrefix("align:") ? "そろった" : $0 }
    }

    /// 持っているアイテムを置き場所に使う。何か起きたら true
    @discardableResult
    func use(on place: String) -> Bool {
        guard let item = heldItem else { return false }
        // 時計は、使うと針を合わせる画面が開く。氷などに使ったのなら、まだ動かせなくても、まちがいに数えない
        if item == ToolKind.clock.itemID, engine.isClockPlace(place) {
            if let g = engine.clock(at: place, in: state) { open(.clock(g.id)) } else { enqueueBanner("ここの 時間は、いまは 変わらないみたい") }
            return true
        }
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
        } else if engine.useTargets(of: item, in: state, anyTime: true).contains(place) {
            enqueueBanner("いまの 時間では、何も 起きないみたい…")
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
            enqueueBanner(roomHour == nil ? "ことばに 何かが こたえた… でも、ここでは ないみたい" : "ことばに 何かが こたえた… でも、場所か 時間が ちがうみたい")
        }
    }

    // MARK: 時間の仕掛け

    /// 部屋の今の時刻（部屋の時刻を使わないコースなら nil）
    var roomHour: Int? { engine.roomHour(in: state) }

    /// 部屋の時刻を変えた
    func setRoomHour(_ hour: Int) {
        let changed = course.eras == nil ? RoomHours.wrap(hour) != roomHour : hour != roomHour
        sheet = nil
        if changed { enqueueBanner("🕰️ 部屋が「\(course.timeLabel(hour))」に なった") }
        send(.roomTimeSet(hour: hour))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// 時計を合わせた。何か起きたら、画面を閉じて true
    func setClock(_ place: String, hours: Int) -> Bool {
        let before = state
        send(.clockSet(target: place, hours: hours))
        guard state != before else {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return false
        }
        sheet = nil
        return true
    }

    // MARK: 空中ペン（指で画面に描く）

    func penBegan(at point: CGPoint) {
        penFadeID += 1
        if penSuccess {
            penSuccess = false
            penStrokes = []
        }
        penTouched = []
        penDepth = ar.penDepth(near: point)
        guard let p = ar.worldPoint(screen: point, depth: penDepth) else { return }
        penStrokes.append([p])
        penTouch(at: point)
    }

    func penMoved(to point: CGPoint) {
        // 結べたあとは、まだ指が動いていても、できた形をくずさない
        guard !penStrokes.isEmpty, !penSuccess, let p = ar.worldPoint(screen: point, depth: penDepth) else { return }
        penStrokes[penStrokes.count - 1].append(p)
        penTouch(at: point)
    }

    func penEnded() {
        if !penSuccess { schedulePenFade(after: 8) }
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
        } else if let thing = ar.thingID(at: point) {
            use(on: thing)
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
        expiryTask?.cancel()
        clearRecords()
        correct = nil
        heldItem = nil
        progressBadges = [:]
        resetNextStep()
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
