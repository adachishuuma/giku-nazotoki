import AVFoundation
import Observation
import Speech

/// 拡声器を持っている間だけ、マイクで声を聞いて文字にする係。
/// 言葉が合っているかは決めない（onHeard で PlayViewModel に渡し、NazoCore が比べる）。
/// 端末の中だけで文字にできる iPhone では、声を外に送らない。できない iPhone では Apple に送って文字にする。
@MainActor
@Observable
final class VoiceListener {
    enum Status: Equatable {
        case off
        case preparing
        case listening
        /// 使えない理由（画面にそのまま出す）。settings なら、設定アプリを開けば直せる
        case failed(String, settings: Bool)
    }

    private(set) var status: Status = .off
    /// いま聞こえている言葉（途中の結果も入る）
    private(set) var heard = ""
    /// 声の大きさ 0〜1
    private(set) var level: Double = 0

    /// 聞こえた文の候補を渡す。言葉が合ったら true を返す（聞き取りを最初からやり直す）
    @ObservationIgnored var onHeard: (([String]) -> Bool)?
    /// 来やすい言葉（認識のたすけにする）
    @ObservationIgnored var expectedWords: () -> [String] = { [] }

    @ObservationIgnored private let mic = MicPump()
    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ja-JP"))
    @ObservationIgnored private var recognition: SFSpeechRecognitionTask?
    @ObservationIgnored private var runTask: Task<Void, Never>?
    /// 今の聞き取りの番号。やり直したあとに届いた、前の聞き取りの結果を捨てるため
    @ObservationIgnored private var session = 0
    @ObservationIgnored private var sessionStart = Date()
    @ObservationIgnored private var lastHeardAt = Date()
    @ObservationIgnored private var restartAt: Date?
    @ObservationIgnored private var quickFailures = 0

    /// ★仮：この秒数だけ続きが聞こえなければ、1 つの言葉が終わったとみなす
    private static let utteranceGap = 2.0
    /// ★仮：1 回の聞き取りの長さ（Apple の決まりで約 1 分まで）
    private static let maxSession = 50.0

    func start() {
        guard runTask == nil else { return }
        status = .preparing
        heard = ""
        level = 0
        quickFailures = 0
        runTask = Task { [weak self] in await self?.run() }
    }

    func stop() {
        guard runTask != nil || status != .off else { return }
        runTask?.cancel()
        runTask = nil
        endRecognition()
        mic.stop()
        status = .off
        heard = ""
        level = 0
    }

    private func run() async {
        if let problem = await Self.permissionProblem() {
            if !Task.isCancelled { status = problem }
            return
        }
        guard !Task.isCancelled else { return }
        guard let recognizer, recognizer.isAvailable else {
            status = .failed("今は 声を 聞き取れません。通信を 確かめてね", settings: false)
            return
        }
        var micFailures = 0
        while !Task.isCancelled {
            do {
                try await mic.start()
            } catch {
                guard !Task.isCancelled else { return }
                micFailures += 1
                if micFailures >= 3 {
                    status = .failed("マイクを 使えません。電話や ほかのアプリで 使っていないか 確かめてね", settings: false)
                    return
                }
                try? await Task.sleep(for: .seconds(1))
                continue
            }
            // 待っている間に「やめる」が押されていたら、stop が後から必ずマイクを閉じる
            guard !Task.isCancelled else { return }
            micFailures = 0
            status = .listening
            beginRecognition(recognizer)
            while !Task.isCancelled, !mic.isBroken {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                level = mic.level
                if quickFailures >= 5 {
                    endRecognition()
                    mic.stop()
                    level = 0
                    status = .failed("うまく 聞き取れません。通信と、設定の「一般 → キーボード → 音声入力」を 確かめてね", settings: false)
                    return
                }
                let now = Date()
                if let at = restartAt {
                    if now >= at { beginRecognition(recognizer) }
                } else if !heard.isEmpty && now.timeIntervalSince(lastHeardAt) > Self.utteranceGap
                    || now.timeIntervalSince(sessionStart) > Self.maxSession {
                    beginRecognition(recognizer)
                }
            }
            // 電話やイヤホンの抜き差しでマイクが止まった：開き直す
            guard !Task.isCancelled else { return }
            endRecognition()
            mic.stop()
            status = .preparing
        }
    }

    // MARK: 文字にする

    private func beginRecognition(_ recognizer: SFSpeechRecognizer) {
        endRecognition()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .confirmation
        request.contextualStrings = expectedWords()
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        heard = ""
        sessionStart = Date()
        lastHeardAt = sessionStart
        let id = session
        recognition = Self.recognize(request, with: recognizer) { [weak self] texts, ended in
            Task { @MainActor in self?.received(texts, ended: ended, session: id) }
        }
        mic.feed(request)
    }

    private func endRecognition() {
        session += 1
        restartAt = nil
        mic.feed(nil)
        recognition?.cancel()
        recognition = nil
    }

    private func received(_ texts: [String], ended: Bool, session id: Int) {
        guard id == session, status == .listening else { return }
        if let first = texts.first, !first.isEmpty {
            quickFailures = 0
            if first != heard {
                heard = first
                lastHeardAt = Date()
            }
            if onHeard?(texts) == true {
                // 同じ声で 2 回動かないように、聞き取りをやり直す（onHeard の中で止まっていたら何もしない）
                if id == session { restart(after: 0) }
                return
            }
        }
        if ended {
            // 何も言わないでいても終わる。すぐに終わるのが続くときだけ、使えないとみなす
            if texts.isEmpty { quickFailures = Date().timeIntervalSince(sessionStart) < 1 ? quickFailures + 1 : 0 }
            restart(after: texts.isEmpty ? 0.3 : 0)
        }
    }

    private func restart(after seconds: Double) {
        endRecognition()
        restartAt = Date().addingTimeInterval(seconds)
    }

    /// 結果はどのスレッドで届くか分からないので、文字だけ取り出して渡す
    private nonisolated static func recognize(_ request: SFSpeechAudioBufferRecognitionRequest, with recognizer: SFSpeechRecognizer,
                                              onResult: @escaping @Sendable ([String], Bool) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { @Sendable result, error in
            let texts = result?.transcriptions.map(\.formattedString) ?? []
            onResult(texts, error != nil || result?.isFinal == true)
        }
    }

    // MARK: 許可

    /// 使えないときの理由。使えるなら nil。まだ聞いていなければ、ここで許可を求める
    private static func permissionProblem() async -> Status? {
        // 使う理由の文がアプリの設定にないまま許可を求めると、アプリが落ちる
        for key in ["NSMicrophoneUsageDescription", "NSSpeechRecognitionUsageDescription"] {
            let text = Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
            if text.isEmpty { return .failed("アプリの準備が まだです（Xcode の Info に \(key) を足してください）", settings: false) }
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            return .failed("拡声器を 使うには、マイクの許可が いります", settings: true)
        }
        guard await speechAuthorization() == .authorized else {
            return .failed("拡声器を 使うには、音声認識の許可が いります", settings: true)
        }
        return nil
    }

    private nonisolated static func speechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { @Sendable in c.resume(returning: $0) }
        }
    }
}

/// マイクの音を、いまの聞き取りに流す。
/// 開く・閉じるは時間がかかるので、画面が止まらないよう専用の列で順番に行う。
/// engine と observers は queue の中だけ、それ以外は lock の中だけで触る。
private nonisolated final class MicPump: @unchecked Sendable {
    private struct NoInput: Error {}

    private let queue = DispatchQueue(label: "NazoAR.mic")
    private var engine: AVAudioEngine?
    private var observers: [NSObjectProtocol] = []

    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var currentLevel = 0.0
    private var broken = false

    var level: Double { lock.withLock { currentLevel } }
    /// 電話などでマイクが止まった
    var isBroken: Bool { lock.withLock { broken } }

    /// 音を流す先を替える。前の聞き取りには、音が終わったと伝える
    func feed(_ new: SFSpeechAudioBufferRecognitionRequest?) {
        let old = lock.withLock {
            defer { request = new }
            return request
        }
        old?.endAudio()
    }

    func start() async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    try self.open()
                    c.resume()
                } catch {
                    self.close()
                    c.resume(throwing: error)
                }
            }
        }
    }

    func stop() { queue.async { self.close() } }

    private func open() throws {
        close()
        lock.withLock { broken = false }
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .mixWithOthers])
        // 聞いている間も、正解の音と振動を止めない
        try? audio.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try audio.setActive(true)
        let engine = AVAudioEngine()
        self.engine = engine
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        // マイクがないまま音を取り出そうとすると、アプリが落ちる
        guard format.sampleRate > 0, format.channelCount > 0 else { throw NoInput() }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { @Sendable [weak self] buffer, _ in self?.push(buffer) }
        engine.prepare()
        try engine.start()
        for name in [Notification.Name.AVAudioEngineConfigurationChange, AVAudioSession.interruptionNotification,
                     AVAudioSession.mediaServicesWereResetNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { @Sendable [weak self] _ in
                // 電話などの割りこみでは必ず、つなぎ方が変わったときは止まっていれば、開き直す
                self?.checkRunning(always: name != .AVAudioEngineConfigurationChange)
            })
        }
    }

    private func close() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard let engine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
        lock.withLock { currentLevel = 0 }
        let audio = AVAudioSession.sharedInstance()
        try? audio.setActive(false, options: .notifyOthersOnDeactivation)
        try? audio.setCategory(.soloAmbient)
    }

    private func checkRunning(always: Bool) {
        queue.async {
            guard let engine = self.engine, always || !engine.isRunning else { return }
            self.lock.withLock { self.broken = true }
        }
    }

    /// 音のスレッドから呼ばれる
    private func push(_ buffer: AVAudioPCMBuffer) {
        var sum: Float = 0
        let n = Int(buffer.frameLength)
        if let data = buffer.floatChannelData?[0], n > 0 {
            for i in 0..<n { sum += data[i] * data[i] }
        }
        // −50dB（静か）〜−10dB（大きな声）を 0〜1 にする ★仮
        let db = 10 * log10(Double(sum) / Double(max(n, 1)) + 1e-9)
        let level = min(1, max(0, (db + 50) / 40))
        let request = lock.withLock {
            currentLevel = level
            return self.request
        }
        request?.append(buffer)
    }
}
