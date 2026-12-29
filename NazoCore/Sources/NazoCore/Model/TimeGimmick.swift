import Foundation

// 時間を使う仕掛けの部品：ふしぎな時計・じわじわ増える手がかり（rule-engine.md「時間の仕掛け」）。

/// 朝・昼・夕方・夜。部屋の時刻に合わせた空の色に使う（RoomTime）
public enum DayPhase: Sendable {
    case morning, noon, evening, night

    public var label: String {
        switch self {
        case .morning: "朝"
        case .noon: "昼"
        case .evening: "夕方"
        case .night: "夜"
        }
    }

    public var emoji: String {
        switch self {
        case .morning: "🌅"
        case .noon: "☀️"
        case .evening: "🌇"
        case .night: "🌙"
        }
    }
}

// MARK: - ふしぎな時計

/// 部屋に置いてある、時間で変わる物。道具の時計を使って針を進めると、姿が変わる
public enum ClockScene: String, Codable, CaseIterable, Sendable {
    /// 氷がとける
    case ice
    /// 影が動く
    case shadow
    /// 日付が変わる
    case date

    public var label: String {
        switch self {
        case .ice: "氷がとける"
        case .shadow: "影が動く"
        case .date: "日付が変わる"
        }
    }

    /// 部屋に置いておく物の名前と、形（アプリが用意した形の名前）
    public var object: String {
        switch self {
        case .ice: "氷"
        case .shadow: "日時計"
        case .date: "日めくり"
        }
    }

    public var emoji: String {
        switch self {
        case .ice: "🧊"
        case .shadow: "🌤️"
        case .date: "📅"
        }
    }

    public var model: String {
        switch self {
        case .ice: "ice"
        case .shadow: "sundial"
        case .date: "calendar"
        }
    }

    /// 選べる「何時間後」。日付のほかは、針がひとまわりする前まで
    public var hours: ClosedRange<Int> { self == .date ? 1...23 : 1...11 }
}

/// ふしぎな時計の決まり：start 時から始まり、hours 時間進めると当たり
public struct ClockSetting: Equatable, Sendable {
    public static let startRange = 0...23
    public static let hoursRange = 1...23

    public var start: Int
    public var hours: Int
    public var scene: ClockScene

    public init(start: Int = 8, hours: Int = 4, scene: ClockScene = .ice) {
        self.scene = scene
        self.start = min(max(start, Self.startRange.lowerBound), Self.startRange.upperBound)
        self.hours = min(max(hours, scene.hours.lowerBound), scene.hours.upperBound)
    }

    /// 時刻の言い方（24 時を越えたら次の日の時刻）
    public static func timeLabel(_ hour: Int) -> String {
        switch ((hour % 24) + 24) % 24 {
        case 0: "夜中の0時"
        case 12: "昼の12時"
        case let h where h < 12: "午前\(h)時"
        case let h: "午後\(h - 12)時"
        }
    }

    /// 進めた先のことを、時刻をそのまま言わずに伝えることば
    var guide: String {
        let now = Self.timeLabel(start)
        switch scene {
        case .ice:
            return hours == 1 ? "\(now)の 氷。1時間で ぜんぶ とける。中に 何か 見える…"
                : "\(now)の 氷。1時間に \(hours)分の1ずつ とける。中に 何か 見える…"
        case .shadow:
            return "\(now)の 影は、1時間に 1めもり 動く。影が ★に とどくとき、ひみつが あらわれる…"
        case .date:
            let after = start + hours - 24
            if after < 0 { return "\(now)の 日めくり。\(hours)時間後に、ひみつの とびらが ひらく…" }
            return after == 0 ? "\(now)の 日めくり。日付が 変わる ちょうど その時、ひみつの とびらが ひらく…"
                : "\(now)の 日めくり。日付が 変わって \(after)時間後、ひみつの とびらが ひらく…"
        }
    }

    var hint: String { "持ち物の「\(ToolKind.clock.name)」で、\(scene.object)の 時間を \(hours)時間 進めてみよう" }
}

extension Engine {
    /// 時計を使う物（氷・日時計・日めくり）がある場所か。まだ動かせない物や、もう動かした物も入る
    public func isClockPlace(_ place: String) -> Bool {
        course.gimmicks.contains { if case .setClock(place, _, _, _) = $0.trigger { true } else { false } }
    }

    /// この場所で、いま道具の時計を使って動かせる仕掛け
    public func clock(at place: String, in state: GameState) -> Gimmick? {
        guard !state.cleared else { return nil }
        return course.gimmicks.first { g in
            if case .setClock(place, _, _, _) = g.trigger { isPending(g, in: state) } else { false }
        }
    }

    /// 時間のきっかけ（timer）で、いま動かすものがあるか。あるときだけ、できごと tick を送ればよい
    public func hasDueTimer(in state: GameState, elapsed: Double) -> Bool {
        let sensors = Sensors(elapsed: elapsed)
        let run = Run(course: course, state: state, sensors: sensors)
        return course.gimmicks.contains { g in
            guard case .timer = g.trigger, !(g.repeat == .once && state.fired.contains(g.id)) else { return false }
            return run.timerIsDue(g, now: elapsed) && g.conditions.allSatisfy { run.check($0, sensors: sensors) }
        }
    }
}

// MARK: - じわじわ増える手がかり

/// 謎カードをはじめて開いてから、seconds 秒ごとに 1 つずつ増える手がかり
public struct TimedClues: Equatable, Sendable {
    public static let maxCount = 3
    public static let secondsChoices = [15, 30, 60, 120]

    public var texts: [String]
    public var seconds: Int

    public init(_ texts: [String], seconds: Int = 30) {
        self.texts = texts
        self.seconds = seconds
    }

    // 答えを直しても合うように、文字数や頭の文字は印で持ち、見せるときに今の答えから作る
    public static let countToken = "@文字数"
    public static let firstToken = "@はじめ"
    public static let lastToken = "@おわり"

    /// 印を、今の答えに合わせた文にする
    public static func expand(_ text: String, answer: String) -> String {
        let letters = Answers.letters(of: answer)
        return switch text {
        case countToken: "答えは \(letters.count)文字"
        case firstToken: "はじめの文字は「\(letters.first.map(String.init) ?? "？")」"
        case lastToken: "おわりの文字は「\(letters.last.map(String.init) ?? "？")」"
        default: text
        }
    }

    /// おまかせの手がかり。短い答えでは、全部の文字が分かってしまわないようにする
    public static func suggested(for answer: String) -> TimedClues {
        let n = Answers.letters(of: answer).count
        return TimedClues(n > 2 ? [countToken, firstToken, lastToken] : n == 2 ? [countToken, firstToken] : [countToken])
    }
}

extension Course {
    static let cluePrefix = "clue:"

    /// じわじわ手がかりの仕掛けか（作る画面の「自分で組み立てた仕掛け」には出さない）
    public static func isClueGimmick(_ id: String) -> Bool { id.hasPrefix(cluePrefix) }

    public func timedClues(of questionID: String) -> TimedClues? {
        let list = gimmicks.filter { $0.id.hasPrefix("\(Self.cluePrefix)\(questionID):") }
        guard case .timer(let seconds, _)? = list.first?.trigger else { return nil }
        let texts = list.flatMap(\.actions).compactMap { if case .clue(_, let t) = $0 { t } else { nil } }
        return TimedClues(texts, seconds: Int(seconds))
    }

    /// 手がかりを決める。nil か空ならやめる
    public mutating func setTimedClues(_ clues: TimedClues?, for questionID: String) {
        gimmicks.removeAll { $0.id.hasPrefix("\(Self.cluePrefix)\(questionID):") }
        guard let clues, let q = question(questionID) else { return }
        for (i, text) in clues.texts.prefix(TimedClues.maxCount).enumerated() {
            gimmicks.append(Gimmick(id: "\(Self.cluePrefix)\(questionID):\(i + 1)", title: "\(q.title)の手がかり\(i + 1)",
                                    trigger: .timer(seconds: Double(clues.seconds * (i + 1)), from: questionID),
                                    conditions: [.not(.solved(.question(questionID)))],
                                    actions: [.clue(question: questionID, text: text), .haptic(style: .light)]))
        }
    }

    /// 今の謎に合わせて並べ直す。なくなった謎の手がかりは消す
    mutating func refreshTimedClues() {
        let all = allQuestions.map { ($0.id, timedClues(of: $0.id)) }
        gimmicks.removeAll { Self.isClueGimmick($0.id) }
        for (id, clues) in all { setTimedClues(clues, for: id) }
    }
}

extension Engine {
    /// いま見えている手がかり（今の答えに合わせた文）
    public func clues(for questionID: String, in state: GameState) -> [String] {
        let answer = course.question(questionID)?.answers.first ?? ""
        return (state.clues?[questionID] ?? []).map { TimedClues.expand($0, answer: answer) }
    }

    /// 次の手がかりまでの秒。もう増えないなら nil
    public func nextClue(for questionID: String, in state: GameState, elapsed: Double) -> Double? {
        guard let opened = state.times?[questionID], !state.isSolved(questionID) else { return nil }
        return course.gimmicks.compactMap { g -> Double? in
            guard Course.isClueGimmick(g.id), !state.fired.contains(g.id),
                  case .timer(let seconds, questionID) = g.trigger else { return nil }
            return max(0, seconds - (elapsed - opened))
        }.min()
    }

    /// 早わざの星（3〜1）。手がかりが増える前に解くほど多い。じわじわ手がかりのない謎は nil（★仮：1 つ見るたびに 1 つ減る）
    public func stars(for questionID: String, in state: GameState) -> Int? {
        guard course.timedClues(of: questionID) != nil else { return nil }
        return max(1, 3 - (state.clues?[questionID]?.count ?? 0))
    }

    /// 解いた謎の星の合計と、満点。星のある謎がなければ nil
    public func starTotal(in state: GameState) -> (got: Int, max: Int)? {
        let ids = course.allQuestions.map(\.id).filter { course.timedClues(of: $0) != nil }
        guard !ids.isEmpty else { return nil }
        return (ids.filter { state.isSolved($0) }.compactMap { stars(for: $0, in: state) }.reduce(0, +), ids.count * 3)
    }
}
