import NazoCore
import SwiftUI

extension RevealStyle {
    var icon: String {
        switch self {
        case .look: "eye.fill"
        case .rub: "hand.draw.fill"
        case .approach: "figure.walk"
        case .chest: "shippingbox.fill"
        case .keyChest: "key.fill"
        case .dark: "lightbulb.fill"
        }
    }

    var label: String {
        switch self {
        case .look: "2秒 見つめると出る"
        case .rub: "3回 こすると出る"
        case .approach: "近づくと出る"
        case .chest: "宝箱をタップすると出る"
        case .keyChest: "カギで宝箱を開けると出る"
        case .dark: "まっくらな部屋で あかりをつけると出る"
        }
    }
}

/// 謎の出し方を選ぶ欄。選ぶだけで、旗・仕掛け・アイテムはアプリが作る（NazoCore の Reveal）
struct RevealSection: View {
    var model: EditorModel
    var questionID: String

    var body: some View {
        let course = model.course
        let reveal = course.reveal(of: questionID)
        let sources = course.keySources(for: questionID)
        let handMade = reveal == nil ? course.question(questionID)?.appearsWhen : nil
        Section {
            row(icon: "sparkle", title: questionID == course.finale.id ? "ターンが全部終わったら出る" : "そのまま出る（小さな光を探す）",
                selected: reveal == nil && handMade == nil) { set(nil) }
            if let handMade {
                row(icon: "flag.fill", title: "自分で作った仕掛けで出る（旗 \(handMade)）", selected: true) {}
            }
            ForEach(RevealStyle.allCases, id: \.self) { s in
                let blocked = s == .keyChest && sources.isEmpty
                row(icon: s.icon, title: blocked ? "\(s.label)（前に謎がないので使えない）" : s.label, selected: reveal?.style == s) {
                    guard reveal?.style != s else { return }
                    set(Reveal(s, keyFrom: s == .keyChest ? sources.suffix(2).map(\.id) : []))
                }
                .disabled(blocked)
            }
        } header: {
            Text("謎の出し方")
        } footer: {
            Text("全部の謎に仕掛けを付けなくて大丈夫。ときどき入れると、わくわくするよ。")
        }
        if let reveal {
            Section {
                TextField("例：\(reveal.style.defaultGuide)", text: Binding(
                    get: { reveal.guide },
                    set: { set(Reveal(reveal.style, guide: $0, hint: reveal.hint, keyFrom: reveal.keyFrom)) }
                ), axis: .vertical)
                .lineLimit(1...3)
            } header: {
                Text("地図に書く なぞめいたことば")
            } footer: {
                Text(reveal.guide.isEmpty
                     ? "空なので、部屋に吹き出しも出ません（むずかしい仕掛けになるよ）。"
                     : "やり方は書かずに、「ためしてみたい！」と思わせよう。部屋の「\(course.question(questionID)?.place.flatMap { course.place($0)?.label } ?? "その場所")」には、小さな吹き出しだけ出ます。")
            }
            Section {
                TextField("例：\(reveal.style.defaultHint)", text: Binding(
                    get: { reveal.hint },
                    set: { set(Reveal(reveal.style, guide: reveal.guide, hint: $0, keyFrom: reveal.keyFrom)) }
                ), axis: .vertical)
                .lineLimit(1...3)
            } header: {
                Text("こまったときの ヒント")
            } footer: {
                Text("ヒントを開いたときだけ見えます。1つ目は場所の名前、2つ目がこのことばです。")
            }
            if reveal.style == .keyChest {
                Section {
                    ForEach(sources, id: \.id) { q in
                        let on = reveal.keyFrom.contains(q.id)
                        row(icon: "puzzlepiece.fill", title: CreationGuide.location(of: q.id, in: course), selected: on) {
                            let picked = sources.map(\.id).filter { $0 == q.id ? !on : reveal.keyFrom.contains($0) }
                            set(Reveal(.keyChest, guide: reveal.guide, hint: reveal.hint, keyFrom: picked))
                        }
                        .disabled(!on && reveal.keyFrom.count >= Reveal.maxKeySources)
                    }
                } header: {
                    Text("カギは どの謎でもらえる？")
                } footer: {
                    if reveal.keyFrom.isEmpty {
                        Text("1つ以上えらんでね。このままだと宝箱が開きません。").foregroundStyle(PlayStyle.redText)
                    } else {
                        Text(reveal.keyFrom.count == 1 ? "この謎を解くと、カギがもらえます。"
                             : "それぞれの謎で「カギのかけら」がもらえます。持ち物で \(reveal.keyFrom.count)つを合わせると、カギになります。")
                    }
                }
            }
        }
    }

    private func set(_ reveal: Reveal?) {
        if reveal != nil, model.course.question(questionID)?.place == nil { model.addPlace(forQuestion: questionID) }
        model.update { $0.setReveal(reveal, for: questionID) }
    }

    private func row(icon: String, title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(PlayStyle.goldText).frame(width: 26)
                Text(title).foregroundStyle(.primary).multilineTextAlignment(.leading)
                Spacer()
                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(PlayStyle.green) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
