import NazoCore
import Observation
import SwiftUI

/// 作る画面の行き先
enum EditRoute: Hashable {
    case turn(String)
    case question(String)
    case finale
    case gimmick(String)
    /// 時刻で姿が変わる物（物の ID）
    case prop(String)
    /// 時間で変わる持ち物（変化の ID）
    case itemChange(String)
    /// 設置（AR）。置き場所 ID を渡すと、その置き場所を選んだ状態で開く
    case placement(String?)
    /// そろう絵の設置（カメラ）。置き場所 ID を渡すと、そのそろう絵を直す
    case alignArt(String?)
    /// 物を置く・ふるまいを決める（M8）。物 ID を渡すと、その物を直す
    case thing(String?)
    case validation
    case courseInfo
    /// くわしい設定（置き場所の名前・アイテム・旗と数の記憶）
    case details
}

/// 作っているコース。ID はアプリが決め、作る人には名前だけ見せる（参照が壊れないように）。
@MainActor
@Observable
final class EditorModel {
    var course: Course {
        didSet { dirty = true }
    }
    var dirty = false
    /// 作り方の練習（スポットライトの案内つき）で作っている
    var tutorial = false

    init(course: Course) {
        self.course = course
    }

    func update(_ change: (inout Course) -> Void) {
        var c = course
        change(&c)
        c.refreshReveals()  // 「謎の出し方」の仕掛けを、いつも今の形に合わせておく
        c.fitJoinPicks()  // 合言葉を先に決めたターンは、小問の答えに合わせてつなぎ方を直す
        course = c
    }

    /// 答えの種類（ことば・数字）を変える。キーワードを先に決めたターンでは、ことばの小問の数をそろえ直す
    func setAnswerKind(_ kind: AnswerKind, for id: String) {
        // キーワードの文字を入れる小問は、数字の答えにできない
        if kind == .number, course.requiredLetter(for: id) != nil { return }
        update { c in
            let value: AnswerKind? = kind == .word ? nil : kind
            if c.finale.id == id {
                c.finale.answerKind = value
                return
            }
            for ti in c.turns.indices {
                guard let qi = c.turns[ti].questions.firstIndex(where: { $0.id == id }) else { continue }
                c.turns[ti].questions[qi].answerKind = value
                if let clue = c.turns[ti].clue { c.setTurnWord(c.turns[ti].id, clue) }
            }
        }
    }

    // MARK: ID

    func newID(_ prefix: String) -> String {
        let used = Set(course.places.map(\.id) + course.items.map(\.id) + course.gimmicks.map(\.id) + course.turns.map(\.id)
            + course.allThings.map(\.id) + course.timeProps.map(\.id) + (course.itemChanges ?? []).map(\.id)
            + course.turns.flatMap { $0.questions.map(\.id) } + [course.finale.id])
        var n = 1
        while used.contains("\(prefix)_\(n)") { n += 1 }
        return "\(prefix)_\(n)"
    }

    // MARK: 探して書き換える Binding

    func turn(_ id: String) -> Binding<Turn>? {
        guard let i = course.turns.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { self.course.turns.indices.contains(i) ? self.course.turns[i] : Turn(id: id, title: "", questions: [], join: JoinRule([]), answers: []) },
            set: { v in if self.course.turns.indices.contains(i) { self.update { $0.turns[i] = v } } }
        )
    }

    func question(_ id: String) -> Binding<Question>? {
        for (ti, t) in course.turns.enumerated() {
            if let qi = t.questions.firstIndex(where: { $0.id == id }) {
                return Binding(
                    get: {
                        guard self.course.turns.indices.contains(ti), self.course.turns[ti].questions.indices.contains(qi) else {
                            return Question(id: id, title: "", prompt: Prompt(text: ""), answers: [])
                        }
                        return self.course.turns[ti].questions[qi]
                    },
                    set: { v in
                        guard self.course.turns.indices.contains(ti), self.course.turns[ti].questions.indices.contains(qi) else { return }
                        self.update { $0.turns[ti].questions[qi] = v }
                    }
                )
            }
        }
        return nil
    }

    func gimmick(_ id: String) -> Binding<Gimmick>? {
        guard let i = course.gimmicks.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { self.course.gimmicks.indices.contains(i) ? self.course.gimmicks[i] : Gimmick(id: id, title: "", trigger: .start, actions: []) },
            set: { v in if self.course.gimmicks.indices.contains(i) { self.update { $0.gimmicks[i] = v } } }
        )
    }

    var finale: Binding<Finale> {
        Binding(get: { self.course.finale }, set: { v in self.update { $0.finale = v } })
    }

    // MARK: 作り始め

    /// 宝さがしのもとで始める（中身は全部入れかわる）
    func startHunt(_ size: TreasureHunt) {
        course = size.course(id: course.id)
    }

    /// 選んだ宝さがしを、まだ何も直していないか（直す前なら選び直せる）
    var untouchedHunt: TreasureHunt? {
        TreasureHunt.allCases.first { $0.course(id: course.id) == course }
    }

    /// 自分で考える：空のコースにする
    func startBlank(turns: Int, questions: Int) {
        course = CourseStore.newCourse(id: course.id)
        resize(turns: turns, questions: questions)
    }

    // MARK: 足す・消す

    @discardableResult
    func addTurn() -> String {
        let id = newID("t")
        let qid = newID("q")
        update {
            $0.turns.append(Turn(id: id, title: "ターン\($0.turns.count + 1)",
                                 questions: [Question(id: qid, title: "小問1", prompt: Prompt(text: ""), answers: ["こたえ"], hints: [])],
                                 join: JoinRule([JoinPick(question: qid, index: 1)]), answers: ["こ"], onSolved: [.nextTurn]))
        }
        return id
    }

    @discardableResult
    func addQuestion(to turnID: String, kind: QuestionKind) -> String? {
        guard let ti = course.turns.firstIndex(where: { $0.id == turnID }) else { return nil }
        let id = newID("q")
        let n = course.turns[ti].questions.count + 1
        update {
            $0.turns[ti].questions.append(Question(id: id, kind: kind, title: "小問\(n)", prompt: Prompt(text: ""),
                                                   answers: ["こたえ"], hints: []))
        }
        return id
    }

    func deleteQuestion(_ id: String) {
        update { $0.removeQuestion(id) }
    }

    @discardableResult
    func addGimmick() -> String {
        let id = newID("g")
        update {
            $0.gimmicks.append(Gimmick(id: id, title: "新しい仕掛け", trigger: .start, actions: [.message(text: "何か起きた！")]))
        }
        return id
    }

    // MARK: 作っておいた仕掛けを取り込む

    @discardableResult
    func addPlace(label: String) -> String {
        let id = newID("p")
        update { $0.places.append(Place(id: id, label: label, mode: .hand)) }
        return id
    }

    /// 作り始める前に、コースの大きさ（ターンの数・1 ターンの小問の数）を決める。
    /// まだ何も書いていないコースにだけ使う（中身は作り直す）。
    func resize(turns turnCount: Int, questions perTurn: Int) {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        var n = 0
        var turns: [Turn] = []
        for t in 0..<turnCount {
            var qs: [Question] = []
            for _ in 0..<perTurn {
                let title = "小問\(n < letters.count ? String(letters[n]) : String(n + 1))"
                n += 1
                qs.append(Question(id: "q_\(n)", title: title, prompt: Prompt(text: ""), answers: [], hints: []))
            }
            turns.append(Turn(id: "t_\(t + 1)", title: "ターン\(t + 1)", questions: qs, join: JoinRule([]), answers: [],
                              onSolved: [.nextTurn]))
        }
        let usedPlaces = Set(course.turns.flatMap { $0.questions.compactMap(\.place) })
        update { c in
            c.turns = turns
            c.places.removeAll { usedPlaces.contains($0.id) }
        }
    }

    /// 小問・大謎用の置き場所を作って結び付ける（名前は謎の名前から）
    @discardableResult
    func addPlace(forQuestion questionID: String) -> String {
        let label: String
        if questionID == course.finale.id {
            label = "大謎の場所"
        } else {
            label = "\(course.question(questionID)?.title ?? "謎")の場所"
        }
        let id = addPlace(label: label)
        update { c in
            if c.finale.id == questionID { c.finale.place = id; return }
            for ti in c.turns.indices {
                if let qi = c.turns[ti].questions.firstIndex(where: { $0.id == questionID }) {
                    c.turns[ti].questions[qi].place = id
                }
            }
        }
        return id
    }

    /// 時刻で姿が変わる物を足す（はじめに例を入れておく）
    @discardableResult
    func addProp() -> String {
        let id = newID("prop")
        let name = course.exampleProp(id: id, place: "").name
        let place = addPlace(label: "\(name)の場所")
        update { $0.setProp($0.exampleProp(id: id, place: place)) }
        return id
    }

    /// 時間で変わる持ち物を足す。アイテムが 2 つなければ、例のアイテム（さびた箱とカギ）も作る
    func addItemChange() {
        let id = newID("change")
        // 宝箱のカギなど、アプリが作ったアイテムは、はじめの例には使わない（カギが別の物になって、遊べなくなるため）
        let all = course.plainItems.filter { !Reveal.isTemplateItem($0.id) }
        var ids = all.map(\.id)
        for (name, icon) in [("さびた箱", "📦"), ("箱のカギ", "🗝️")].dropFirst(ids.count) {
            let i = newID("i")
            update { $0.items.append(ItemDef(id: i, name: name, icon: icon)) }
            ids.append(i)
        }
        update { c in
            let last = c.roomStart ?? 0
            c.setItemChange(ItemChange(id: id, item: ids[0], hours: RoomHours(0, c.eras == nil ? 5 : last), into: ids[1], text: "箱が 新品に もどって、開いた！"))
        }
    }

    func addItem() {
        let id = newID("i")
        update { $0.items.append(ItemDef(id: id, name: "新しいアイテム", icon: "📦", model: "box")) }
    }

    func addFlag(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !course.flags.contains(n) else { return }
        update { $0.flags.append(n) }
    }

    func addCounter(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !course.counters.contains(n) else { return }
        update { $0.counters.append(n) }
    }

    /// 「、」か「,」で区切った答えの並び
    static func split(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "、" || $0 == "," || $0 == "，" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    func title(of loc: ValidationIssue.Location) -> EditRoute? {
        switch loc {
        case .turn(let id): .turn(id)
        case .question(let id): .question(id)
        case .finale: .finale
        case .gimmick(let id): course.question(ofTemplate: id).map { $0.id == course.finale.id ? .finale : .question($0.id) } ?? .gimmick(id)
        case .place(let id): .placement(id)
        case .course, .item: nil
        case .thing(let id): .thing(id)
        }
    }
}
