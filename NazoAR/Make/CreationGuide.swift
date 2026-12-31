import NazoCore
import SwiftUI

/// 作る手順。コースの中身から「どこまでできたか」を数え、次にやることを示す。
/// 上から順にやっていけばコースが完成するように並べる。
struct GuideStep: Identifiable {
    enum Kind {
        case course
        case question(turnIndex: Int)
        case join
        case finale
        case map
        case validation
    }

    let id: String
    let kind: Kind
    let title: String
    /// まだのときに出す「次に何をするか」
    let todo: String
    let done: Bool
    let route: EditRoute
    /// 小問のときだけ：考えた・置いた
    var thought: Bool?
    var placed: Bool?
}

@MainActor
enum CreationGuide {
    static let placeholderPrompts: Set<String> = ["", "問題を書いてね", "最後の謎"]
    static let placeholderAnswers: Set<String> = ["こたえ"]

    /// 問題と正解が書けているか（仕掛けの小問は、答えを出す仕掛けも）
    static func isThought(_ q: Question) -> Bool {
        let prompt = q.prompt.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.prompt.puzzle != nil || !placeholderPrompts.contains(prompt), let a = q.answers.first, !placeholderAnswers.contains(a) else { return false }
        return q.kind == .solve || q.gimmick != nil
    }

    /// 何が足りないか（小問の画面の上に出す）
    static func missing(_ q: Question) -> [String] {
        var list: [String] = []
        if q.prompt.puzzle == nil, placeholderPrompts.contains(q.prompt.text.trimmingCharacters(in: .whitespacesAndNewlines)) { list.append("問題の文") }
        if q.answers.first.map({ placeholderAnswers.contains($0) }) ?? true { list.append("正解") }
        if q.kind == .gimmick, q.gimmick == nil { list.append("答えを出す仕掛け") }
        return list
    }

    /// 置き場所がない（手元のメモに出す）か、置き場所を部屋に置いたか
    static func isPlaced(_ placeID: String?, course: Course, ar: ARController) -> Bool {
        guard let placeID else { return true }
        if ar.placedIDs.contains(placeID) { return true }
        return course.place(placeID).map { $0.transform != Place.identity } ?? false
    }

    static func steps(course: Course, ar: ARController, hasMap: Bool, report: ValidationReport) -> [GuideStep] {
        var steps: [GuideStep] = []
        let storyDone = course.title != "新しいコース" && !course.title.isEmpty
            && !course.story.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        steps.append(GuideStep(id: "course", kind: .course, title: "コースの名前と物語を決める",
                               todo: "名前と、遊ぶ人に最初に見せる物語を書こう", done: storyDone, route: .courseInfo))

        for (ti, t) in course.turns.enumerated() {
            for q in t.questions {
                let thought = isThought(q)
                let placed = isPlaced(q.place, course: course, ar: ar)
                let todo: String
                if !thought { todo = "\(missing(q).joined(separator: "・"))を書こう" }
                else if !placed { todo = "部屋に置こう（AR）" }
                else { todo = "" }
                steps.append(GuideStep(id: "q:\(q.id)", kind: .question(turnIndex: ti),
                                       title: "\(t.title)・\(q.title)を考えて置く", todo: todo,
                                       done: thought && placed, route: .question(q.id), thought: thought, placed: placed))
            }
            let joinOK = Answers.joinMatchesOfficial(t) && !(t.answers.first.map { ["こ", ""].contains($0) } ?? true)
            steps.append(GuideStep(id: "join:\(t.id)", kind: .join, title: "\(t.title)の答えをつなぐ",
                                   todo: "小問の答えから文字を取り出して、ターンの答えを決めよう",
                                   done: joinOK, route: .turn(t.id)))
        }

        let f = course.finale.asQuestion
        let finaleThought = isThought(f)
        let finalePlaced = isPlaced(f.place, course: course, ar: ar)
        steps.append(GuideStep(id: "finale", kind: .finale, title: "大謎を考える",
                               todo: finaleThought ? "部屋に置こう（AR）" : "\(missing(f).joined(separator: "・"))を書こう",
                               done: finaleThought && finalePlaced, route: .finale, thought: finaleThought, placed: finalePlaced))
        steps.append(GuideStep(id: "map", kind: .map, title: "部屋の地図を保存する",
                               todo: "設置の画面で部屋を映して「部屋の地図を保存」", done: hasMap, route: .placement(nil)))
        steps.append(GuideStep(id: "validation", kind: .validation, title: "検証でエラーをなくす",
                               todo: "エラー \(report.errors.count) 件。タップして直そう", done: report.isPlayable, route: .validation))
        return steps
    }

    /// 小問の次の小問（「次の謎へ」）
    static func nextQuestion(after id: String, in course: Course) -> Question? {
        let all = course.turns.flatMap(\.questions)
        guard let i = all.firstIndex(where: { $0.id == id }), i + 1 < all.count else { return nil }
        return all[i + 1]
    }

    /// 「ターン1・小問A」のような、今どこかの名前
    static func location(of questionID: String, in course: Course) -> String {
        if questionID == course.finale.id { return "大謎" }
        guard let t = course.turn(containing: questionID), let q = course.question(questionID) else { return "" }
        let ti = (course.turns.firstIndex { $0.id == t.id } ?? 0) + 1
        let n = course.turns.count
        return "\(t.title)（小問のまとまり \(ti)/\(n)）› \(q.title)"
    }

    /// その置き場所に出るもの（小問・大謎・仕掛け）
    static func contents(of placeID: String, in course: Course) -> [String] {
        var list: [String] = []
        for t in course.turns {
            for q in t.questions where q.place == placeID {
                let text = q.prompt.text.isEmpty ? "" : "「\(q.prompt.text.prefix(16))」"
                list.append("🃏 \(t.title)・\(q.title)\(text)")
            }
        }
        if course.finale.place == placeID { list.append("🏁 大謎") }
        for q in course.allQuestions where q.place == placeID {
            if let r = course.reveal(of: q.id) { list.append("⚙️ \(r.style.label)") }
        }
        for g in course.gimmicks where !Reveal.isTemplateGimmick(g.id) && (g.actions.contains(where: { $0.placeID == placeID }) || g.trigger.target == placeID) {
            list.append("⚙️ 仕掛け「\(g.title)」")
        }
        return list
    }
}

/// 作る画面の一番上：手順の一覧と「次にやること」
struct GuideSection: View {
    var steps: [GuideStep]

    var body: some View {
        let doneCount = steps.filter(\.done).count
        let next = steps.first { !$0.done }
        Section {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("できた \(doneCount) / \(steps.count)").font(.system(size: 15, weight: .bold))
                    Spacer()
                    if next == nil { Text("完成！ 試しに遊んでみよう").font(PlayStyle.small).foregroundStyle(PlayStyle.green) }
                }
                ProgressView(value: Double(doneCount), total: Double(max(steps.count, 1)))
                    .tint(PlayStyle.green)
            }
            if let next {
                NavigationLink(value: next.route) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("つぎにやること").font(.system(size: 11, weight: .bold)).foregroundStyle(PlayStyle.gold)
                        Text(next.title).font(.system(size: 17, weight: .bold))
                        Text(next.todo).font(PlayStyle.small).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            ForEach(Array(steps.enumerated()), id: \.element.id) { i, step in
                NavigationLink(value: step.route) {
                    StepRow(number: i + 1, step: step, isNext: step.id == next?.id)
                }
            }
        } header: {
            Text("作る手順（上から順にやると完成）")
        }
    }
}

private struct StepRow: View {
    var number: Int
    var step: GuideStep
    var isNext: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: step.done ? "checkmark.circle.fill" : isNext ? "arrow.right.circle.fill" : "circle")
                .foregroundStyle(step.done ? PlayStyle.green : isNext ? PlayStyle.gold : .secondary)
                .font(.system(size: 20))
            VStack(alignment: .leading, spacing: 3) {
                Text("\(number). \(step.title)")
                    .font(.system(size: 14, weight: isNext ? .bold : .regular))
                    .foregroundStyle(step.done ? .secondary : .primary)
                if let thought = step.thought, let placed = step.placed {
                    HStack(spacing: 4) {
                        StatusChip(text: "考えた", on: thought)
                        StatusChip(text: "置いた", on: placed)
                    }
                }
            }
        }
    }
}

struct StatusChip: View {
    var text: String
    var on: Bool

    var body: some View {
        Text((on ? "✓ " : "") + text)
            .font(.system(size: 10, weight: .bold))
            .lineLimit(1)
            .foregroundStyle(on ? .white : .secondary)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(on ? PlayStyle.green : Color(.systemGray5), in: Capsule())
    }
}

/// 小問・大謎の画面の一番上：今どこの謎か、と、この謎でやること
struct QuestionProgressHeader: View {
    var location: String
    var question: Question
    var placed: Bool

    var body: some View {
        let missing = CreationGuide.missing(question)
        VStack(alignment: .leading, spacing: 8) {
            Text("いま作っている謎").font(.caption2.bold()).foregroundStyle(PlayStyle.goldText)
            Text(location).font(.system(size: 16, weight: .bold))
            FlowLayout(spacing: 6) {
                StepPill(n: 1, text: "問題", done: !missing.contains("問題の文"))
                StepPill(n: 2, text: "正解", done: !missing.contains("正解"))
                if question.kind == .gimmick {
                    StepPill(n: 3, text: "仕掛け", done: question.gimmick != nil)
                }
                StepPill(n: question.kind == .gimmick ? 4 : 3, text: "部屋に置く", done: placed)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct StepPill: View {
    var n: Int
    var text: String
    var done: Bool

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(n).circle")
            Text(text)
        }
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(done ? PlayStyle.greenText : .primary)
        .lineLimit(1)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Color(.secondarySystemBackground), in: Capsule())
    }
}
