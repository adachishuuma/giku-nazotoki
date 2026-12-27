import Foundation
@testable import NazoCore

/// できごとを順に流すための小さな道具
struct Player {
    let engine: Engine
    var state: GameState
    var lastOutputs: [Output] = []
    /// 持ち物のうち、道具（空中ペンなど、はじめから持っている物）を除いたもの
    var held: [String] { state.inventory.filter { ToolKind(itemID: $0) == nil } }
    var lastLog: [String] = []

    init(_ course: Course) {
        engine = Engine(course: course)
        state = .initial(for: course)
    }

    @discardableResult
    mutating func send(_ e: Event, _ sensors: Sensors = Sensors()) -> [Output] {
        let r = engine.process(e, state: state, sensors: sensors)
        state = r.state
        lastOutputs = r.outputs
        lastLog = r.log
        return r.outputs
    }

    var lastActions: [Action] {
        lastOutputs.compactMap { if case .action(let a, _, _) = $0 { a } else { nil } }
    }
}

/// 仕掛けを試すための小さなコース
func miniCourse(gimmicks: [Gimmick], items: [String] = ["a", "b", "c"], flags: [String] = ["f", "g"],
                counters: [String] = ["c"]) -> Course {
    let q1 = Question(id: "q1", kind: .gimmick, title: "小問1", prompt: Prompt(text: "?"), answers: ["あいう"], place: "p1")
    let q2 = Question(id: "q2", title: "小問2", prompt: Prompt(text: "?"), answers: ["かきく"], place: "p2", appearsWhen: "f")
    return Course(
        id: "mini", title: "ミニ",
        places: ["p1", "p2", "p3"].map { Place(id: $0, label: $0, mode: .surface) },
        items: items.map { ItemDef(id: $0, name: $0, icon: "📦") },
        turns: [Turn(id: "t1", title: "ターン1", questions: [q1, q2],
                     join: JoinRule([JoinPick(question: "q1", index: 1)]), answers: ["あ"],
                     onSolved: [.nextTurn])],
        finale: Finale(id: "qf", title: "大謎", prompt: Prompt(text: "?"), answers: ["おわり"]),
        gimmicks: gimmicks, flags: flags, counters: counters
    )
}
