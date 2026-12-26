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
    }

    enum Sheet: Identifiable, Equatable {
        case question(String)
        case inventory
        case hint(String?)
        case memo
        case pause

        var id: String {
            switch self {
            case .question(let q): "q:\(q)"
            case .inventory: "inventory"
            case .hint(let q): "hint:\(q ?? "")"
            case .memo: "memo"
            case .pause: "pause"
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
    /// 部屋の物に使うために持っているアイテム
    var heldItem: String?
    /// 解答用紙に書いた文字（ターン → 小問 → 文字）。シートを閉じても残す。途中保存には入れない
    var sheetEntries: [String: [String: String]] = [:]
    var newItemDot = false
    /// 手に入れたことをまだ見せていないアイテム（正解の表示やシートを閉じてから見せる）
    private(set) var gotItems: [String] = []
    /// 地図のシートで開いているページ
    var memoTab: MemoTab = .map
    /// ノートの上に出しておく謎
    var noteQuestion: String?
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
        self.course = course
        self.store = store
        self.ar = ar
        engine = Engine(course: course)
        save = SaveFile(state: .initial(for: course, startedAt: Date()))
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
        gotItems = []
        sheetEntries = [:]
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
        noteQuestion = nil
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
        phase = .playing
        ar.setCoaching(false)
        if !save.started {
            save.started = true
            if !isTrial { enqueueBanner("部屋のどこかに小さな光がかくれているよ。見つけたらタップ！") }
            send(.start)
            if !engine.guides(in: state).isEmpty { enqueueBanner("古い紙の立て札は、仕掛けの場所。書いてあることを やってみよう") }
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
        ar.eventsEnabled = false
        ar.onEvent = nil
        ar.onTapPlace = nil
        if phase != .cleared && save.started { persist() }
    }

    // MARK: できごと（ここ 1 か所で処理する）

    func send(_ event: GameEvent, sensors: Sensors = Sensors()) {
        guard phase == .playing || phase == .timeUp || (phase == .aligning && event == .start) else { return }
        var s = sensors
        s.elapsed = save.elapsed
        if s.lookingAt == nil { s.lookingAt = isTrial ? trialLookingAt : ar.lookingAt }
        // 1. エンジンに渡す 2. 新しい状態に置き換える 3. 結果を反映する 4. 途中保存
        let result = engine.process(event, state: save.state, sensors: s)
        let before = Set(engine.availableQuestions(in: save.state).map(\.id))
        let had = Set(save.state.inventory)
        save.state = result.state
        if engine.availableQuestions(in: save.state).contains(where: { !before.contains($0.id) }) { revealedAt = Date() }
        // 先に AR へ出してから、開く・きらきらなどの効果をかける（出てきた謎の光にも効くように）
        renderAR()
        reflect(result.outputs, had: had)
        if phase != .cleared { persist() }
        refreshAR()
    }

    /// 結果ごとの反映（play-screens.md 3 章の表）
    private func reflect(_ outputs: [Output], had: Set<String>) {
        let lineDelay = outputs.reduce(0.0) { acc, o in
            if case .action(.drawLines(let ps, let close), _, _) = o { return max(acc, ARController.lineDuration(ps, close: close)) }
            return acc
        }
        for o in outputs {
            switch o {
            case .action(let a, _, _):
                switch a {
                case .message(let text):
                    enqueueBanner(text)
                case .give(let item):
                    if had.contains(item) { break }
                    newItemDot = true
                    // 持ち物で合わせたときは、その画面にできた物が出る
                    if sheet != .inventory, !gotItems.contains(item) { gotItems.append(item) }
                case .openQuestion(let q):
                    // 線を描き終わってから開く
                    Task { @MainActor [weak self] in
                        try? await Task.sleep(for: .seconds(lineDelay + 0.3))
                        self?.open(.question(q))
                    }
                case .effect(let e, let place):
                    ar.playEffect(e, place: place)
                case .sound:
                    AudioServicesPlaySystemSound(1057)
                case .haptic(let style):
                    switch style {
                    case .light: UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
                    case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
                    }
                case .drawLines:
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
            case .chainLimitReached:
                print("連鎖が上限を超えた")
            }
        }
    }

    private func badgeLabel(_ gimmick: String) -> String {
        switch course.gimmick(gimmick)?.trigger {
        case .rub: "こする"
        case .tap: "タップ"
        case .peek: "覗く"
        case .lookAt: "見る"
        case .use: "置く"
        default: course.gimmick(gimmick)?.title ?? ""
        }
    }

    func refreshAR() {
        guard !stopped else { return }
        renderAR()
        ar.eventsEnabled = phase == .playing && sheet == nil && correct == nil && gotItems.isEmpty
    }

    private func renderAR() {
        ar.render(questions: engine.availableQuestions(in: state), guides: engine.guides(in: state), state: state)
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

    /// 今見せるアイテム。正解の表示やシートが出ている間は待つ
    var itemsToShow: [ItemDef] {
        guard correct == nil, sheet == nil else { return [] }
        return gotItems.compactMap { course.item($0) }
    }

    /// カギのかけらが全部そろったときの案内。途中では、あといくつかを言わない
    var gotItemsNote: String? {
        guard let pieces = gotItems.lazy.compactMap({ self.course.keyPieces(with: $0) }).first else { return nil }
        return pieces.allSatisfy { state.has($0) } ? "かけらが全部そろった！\n持ち物で合わせてみよう" : nil
    }

    func closeGotItems(openInventory: Bool = false) {
        gotItems = []
        refreshAR()
        if openInventory {
            newItemDot = false
            open(.inventory)
        }
    }

    // MARK: 操作

    /// 仮想の物をタップした。謎カードなら開く
    func tapped(_ place: String) {
        guard phase == .playing, sheet == nil, correct == nil, gotItems.isEmpty, Date().timeIntervalSince(revealedAt) > 1 else { return }
        let here = engine.availableQuestions(in: state).filter { $0.place == place }
        if let q = here.first(where: { !state.isSolved($0.id) }) ?? here.first {
            open(.question(q.id))
        } else if banner == nil {
            // 仕掛けの場所：何をすればよいかをもう一度伝える
            if let g = engine.guides(in: state).first(where: { $0.place == place }) {
                enqueueBanner(g.text)
            } else if state.visible.contains(where: { $0.action == .show(place: place, what: .model("chest")) }) {
                enqueueBanner("まだ 開かないみたい")
            }
        }
    }

    // MARK: 宝石とノート

    var gems: [EarnedGem] { engine.gems(in: state) }

    var noteData: Data? { store.note(course.id) }

    func saveNote(_ data: Data) {
        if !store.writeNote(data, for: course.id), banner == nil { enqueueBanner("ノートを保存できませんでした") }
    }

    /// 謎カードから、問題を見ながら書けるノートを開く
    func openNote(for question: String) {
        noteQuestion = question
        memoTab = .note
        open(.memo)
    }

    func answer(_ id: String, text: String) {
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
        let happened = state != before
        if happened {
            heldItem = nil
        } else {
            enqueueBanner("合わないみたい")
        }
        return happened
    }

    func drop(at point: CGPoint) {
        guard heldItem != nil else { return }
        if let place = ar.place(at: point, radius: 80) {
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
        gotItems = []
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
        let text = answerSheet(id) == nil ? "このターンの答えは…？" : "解いた答えをマスに書こう。矢印の行を横に読むと…？"
        return Question(id: t.id, title: "\(t.title)の答え", prompt: Prompt(text: text),
                        answers: t.answers, hints: [])
    }

    /// ターンの答えの解答用紙。文字をつながないターンや、ふつうの小問では nil
    func answerSheet(_ id: String) -> AnswerSheet? {
        course.turn(id).flatMap { AnswerSheet(turn: $0) }
    }

    /// 地図を指す吹き出しの文。今のターンの小問が全部解けて、ターンの答えがまだのときだけ出す
    var memoCallout: String? {
        guard correct == nil, gotItems.isEmpty, let turn = currentTurn, !turn.questions.isEmpty, !state.isSolved(turn.id),
              turn.questions.allSatisfy({ state.isSolved($0.id) }) else { return nil }
        return answerSheet(turn.id) == nil ? "ターンの答えを入れよう！" : "解答用紙を埋めよう！"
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
