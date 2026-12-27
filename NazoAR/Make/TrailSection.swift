import NazoCore
import SwiftUI

/// 大謎のひな形「場所を結ぶ」を決める欄。
/// 解いた小問の光を、決めた順にタップすると線で結ばれ、部屋に形が浮かぶ（NazoCore の Trail）。
struct TrailSection: View {
    var model: EditorModel
    /// 手順の画面では、説明を短くする
    var simple = false

    var body: some View {
        let course = model.course
        let trail = course.trail
        let candidates = course.trailCandidates
        Section {
            Toggle(isOn: Binding(
                get: { trail != nil },
                set: { on in
                    if on {
                        // はじめは置いた順。あとで並べ替える
                        model.update { $0.setTrail(Trail(order: candidates.map(\.id))) }
                    } else {
                        model.update { $0.setTrail(nil) }
                    }
                }
            )) {
                Label("解いた謎の場所を、光の線で結ぶ", systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill")
            }
            .disabled(trail == nil && candidates.count < Trail.minCount)

            if let trail {
                orderPicker(trail: trail, candidates: candidates)
                Toggle("最後に最初の場所へ戻って、形を閉じる", isOn: Binding(
                    get: { trail.close },
                    set: { v in model.update { $0.setTrail(trail.with(close: v)) } }
                ))
                Toggle(isOn: Binding(
                    get: { trail.pen },
                    set: { v in model.update { $0.setTrail(trail.with(pen: v)) } }
                )) {
                    Label("🖊️ 空中ペン（道具）で結ぶ", systemImage: "pencil.tip")
                }
                Picker("結べるようになるとき", selection: Binding(
                    get: { trail.afterTurn ?? "" },
                    set: { v in model.update { $0.setTrail(trail.with(afterTurn: .some(v.isEmpty ? nil : v))) } }
                )) {
                    Text("結ぶ謎を全部解いたら").tag("")
                    ForEach(course.turns, id: \.id) { t in
                        if let clue = t.clue {
                            Text("\(t.title)のヒント「\(clue)」が分かったら").tag(t.id)
                        } else {
                            let word = t.answers.first.flatMap { ["", "こ"].contains($0) ? nil : $0 }
                            Text(word.map { "\(t.title)の答え「\($0)」が合ったら" } ?? "\(t.title)の答えが合ったら").tag(t.id)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("結ぶと、線の終わりに浮かぶ文字").font(.subheadline.bold())
                    TextField("例：ひかり（大謎の答えにする）", text: Binding(
                        get: { trail.revealText },
                        set: { v in model.update { $0.setTrail(trail.with(revealText: v)) } }
                    ))
                    .textFieldStyle(.roundedBorder)
                    let text = trail.revealText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty, let t = trail.afterTurn.flatMap({ course.turn($0) }), t.clue != nil {
                        // ヒントの言葉のターンなら、浮かぶ文字がそのターンの答え
                        if t.answers.contains(text) {
                            Label("\(t.title)の答えになっています", systemImage: "checkmark.circle.fill")
                                .font(.footnote).foregroundStyle(PlayStyle.greenText)
                        } else {
                            Button {
                                model.update { c in
                                    if let i = c.turns.firstIndex(where: { $0.id == t.id }) { c.turns[i].answers = [text] }
                                }
                            } label: {
                                Label("「\(text)」を\(t.title)の答えにする", systemImage: "arrow.turn.down.right")
                            }
                        }
                    } else if !text.isEmpty {
                        if course.finale.answers.contains(text) {
                            Label("大謎の答えになっています", systemImage: "checkmark.circle.fill")
                                .font(.footnote).foregroundStyle(PlayStyle.greenText)
                        } else {
                            Button {
                                model.update { $0.finale.answers = [text] }
                            } label: {
                                Label("「\(text)」を大謎の答えにする", systemImage: "arrow.turn.down.right")
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
                if course.finale.prompt.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || course.finale.prompt.text == "最後の謎" {
                    Button {
                        model.update { $0.finale.prompt.text = Trail.examplePrompt }
                    } label: {
                        Label("大謎の問題文に、例を入れる", systemImage: "text.insert")
                    }
                }
            }
        } header: {
            Text("伏線：謎があった場所")
        } footer: {
            footer(trail: trail, candidates: candidates)
        }
    }

    /// 結ぶ順。タップした順に番号が付く。番号の付いた物をタップすると外れる
    @ViewBuilder
    private func orderPicker(trail: Trail, candidates: [Question]) -> some View {
        let course = model.course
        VStack(alignment: .leading, spacing: 8) {
            Text("結ぶ順にタップ").font(.subheadline.bold())
            FlowLayout(spacing: 8) {
                ForEach(candidates, id: \.id) { q in
                    let n = trail.order.firstIndex(of: q.id).map { $0 + 1 }
                    Button {
                        var order = trail.order
                        if let i = order.firstIndex(of: q.id) { order.remove(at: i) } else { order.append(q.id) }
                        model.update { c in
                            // 足りないときは作れないので、選んでいる途中の順を消さないよう、足りる間だけ入れ直す
                            if !c.setTrail(trail.with(order: order)) {
                                c.setTrail(trail)
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(n.map(String.init) ?? "＋")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(n == nil ? Color.secondary : Color.black)
                                .frame(width: 22, height: 22)
                                .background(n == nil ? Color(.tertiarySystemFill) : PlayStyle.gold, in: Circle())
                            VStack(alignment: .leading, spacing: 0) {
                                Text(q.title).font(.caption.bold())
                                Text(q.place.flatMap { course.place($0)?.label } ?? "").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(.secondarySystemBackground), in: Capsule())
                        .overlay(Capsule().stroke(n == nil ? Color.clear : PlayStyle.gold, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(n != nil && trail.order.count <= Trail.minCount)
                }
            }
            // 結ぶ順を、矢印でつないで見せる
            Text(trail.order.compactMap { id in course.question(id).flatMap { $0.place }.flatMap { course.place($0)?.label } }
                    .joined(separator: " → ") + (trail.close ? " → 最初へ" : ""))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func footer(trail: Trail?, candidates: [Question]) -> some View {
        if trail == nil && candidates.count < Trail.minCount {
            Text("部屋に置いた小問が \(Trail.minCount) つ以上あると使えます。")
        } else if trail == nil {
            Text("遊ぶ人が、解いた謎の光を決めた順にタップすると、光の線で結ばれて部屋に形が浮かびます。その形を大謎の答えにすると、「謎があった場所」が伏線になります。")
        } else if !simple {
            Text("例：小問の答えをつなぐと「つなげろ」→ 空中ペンで光を結ぶ → 線の終わりに「ひかり」が浮かぶ → それが大謎の答え。結ぶ順は、大謎の問題文や小問で伝えよう。")
        } else {
            Text("例：ターンの答え「つなげろ」→ 空中ペンで光を結ぶ → 浮かんだ文字が大謎の答え。")
        }
    }
}
