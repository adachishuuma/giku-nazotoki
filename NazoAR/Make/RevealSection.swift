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
        case .clock: "clock.fill"
        case .blacklight: "flashlight.on.fill"
        case .mirror: "rectangle.portrait.on.rectangle.portrait.angled"
        case .megaphone: "megaphone.fill"
        }
    }

    var label: String {
        switch self {
        case .look: "2秒 見つめると出る"
        case .rub: "3回 こすると出る"
        case .approach: "近づくと出る"
        case .chest: "宝箱をタップすると出る"
        case .keyChest: "カギで宝箱を開けると出る"
        case .megaphone: "拡声器を持って、決めた言葉を唱えると出る"
        case .clock: "氷・影・日付に 時計を使うと出る"
        default: "\(tool?.name ?? "道具")を使うと出る（\(tool?.use ?? "")）"
        }
    }
}

extension RevealStyle {
    /// 絵のタイルに書く短い名前
    var shortLabel: String {
        switch self {
        case .look: "見つめる"
        case .rub: "こする"
        case .approach: "近づく"
        case .chest: "宝箱"
        case .keyChest: "カギの宝箱"
        case .clock: "ふしぎな時計"
        default: tool?.name ?? ""
        }
    }
}

/// 謎の出し方を選ぶ欄。選ぶだけで、旗・仕掛け・アイテムはアプリが作る（NazoCore の Reveal）
struct RevealSection: View {
    var model: EditorModel
    var questionID: String
    /// 手順の画面では、絵のタイルだけ見せて、ことばやヒントは折りたたむ
    var simple = false

    var body: some View {
        let course = model.course
        let reveal = course.reveal(of: questionID)
        let sources = course.keySources(for: questionID)
        let handMade = reveal == nil ? course.question(questionID)?.appearsWhen : nil
        Section {
            let plain = questionID == course.finale.id ? "ターンが全部終わったら出る" : "そのまま出る（小さな光を探す）"
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                tile(icon: "sparkle", title: "そのまま", detail: plain, selected: reveal == nil && handMade == nil) { set(nil) }
                ForEach(RevealStyle.allCases.filter { $0.tool == nil }, id: \.self) { s in
                    tile(icon: s.icon, title: s.shortLabel, detail: s.label, selected: reveal?.style == s) {
                        guard reveal?.style != s else { return }
                        // カギの宝箱は、はじめはカギを部屋に隠す（遊ぶ人が探して拾う）
                        set(Reveal(s, keyPlace: s == .keyChest ? keyPlaceID() : nil))
                    }
                }
            }
            .padding(.vertical, 4)
            Text("道具を使うと出る").font(.caption.bold()).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                // 氷・日めくりは「何時間」で決まるので、時代を使うコースでは出さない
                ForEach(RevealStyle.allCases.filter { $0.tool != nil && ($0 != .clock || course.roomStart == nil || course.eras == nil) }, id: \.self) { s in
                    tile(icon: s.icon, title: s.shortLabel, detail: s.label, selected: reveal?.style == s) {
                        guard reveal?.style != s else { return }
                        set(Reveal(s))
                    }
                }
            }
            .padding(.vertical, 4)
            if handMade == nil { Text(reveal?.style.label ?? plain).font(.subheadline).frame(maxWidth: .infinity) }
            if let handMade {
                if let prop = course.timeProps.first(where: { $0.flag == handMade }) {
                    row(icon: "sun.and.horizon.fill", title: "「\(prop.name)」が 変わると出る", selected: true) {}
                } else {
                    row(icon: "flag.fill", title: "自分で作った仕掛けで出る（旗 \(handMade)）", selected: true) {}
                }
            }
        } header: {
            if !simple { Text("謎の出し方") }
        } footer: {
            if !simple { Text("全部の謎に仕掛けを付けなくて大丈夫。ときどき入れると、わくわくするよ。") }
        }
        if let reveal, reveal.style == .megaphone {
            Section {
                TextField("例：ひらけごま、オープンセサミ", text: Binding(
                    get: { SpokenWords.join(reveal.words) },
                    set: { set(reveal.with(words: SpokenWords.split($0))) }
                ))
                Toggle("謎の場所を 映しながら 言う", isOn: Binding(
                    get: { reveal.facing }, set: { set(reveal.with(facing: $0)) }
                ))
            } header: {
                Text("謎を出すために 唱える言葉")
            } footer: {
                if SpokenWords.usable(reveal.words).isEmpty {
                    Text("言葉を 1つ以上 書いてね。このままだと謎が出ません。").foregroundStyle(PlayStyle.redText)
                } else {
                    Text("これは謎の正解ではなく、謎を出すための言葉です。「、」で区切ると、どれを言っても動きます。3文字以上がおすすめ。遊ぶ人には、前の謎の答えやメモで伝えよう。")
                }
            }
        }
        if let reveal { RevealTimeSettings(reveal: reveal, course: course, set: set) }
        if let reveal, simple {
            DisclosureGroup("ことばとヒントを変える") {
                TextField("なぞめいたことば", text: Binding(
                    get: { reveal.guide }, set: { set(reveal.with(guide: $0)) }
                ), axis: .vertical)
                TextField("ヒント", text: Binding(
                    get: { reveal.hint }, set: { set(reveal.with(hint: $0)) }
                ), axis: .vertical)
            }
        }
        if let reveal, !simple {
            Section {
                TextField("例：\(reveal.defaultGuide)", text: Binding(
                    get: { reveal.guide },
                    set: { set(reveal.with(guide: $0)) }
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
                TextField("例：\(reveal.defaultHint)", text: Binding(
                    get: { reveal.hint },
                    set: { set(reveal.with(hint: $0)) }
                ), axis: .vertical)
                .lineLimit(1...3)
            } header: {
                Text("こまったときの ヒント")
            } footer: {
                Text("ヒントを開いたときだけ見えます。1つ目は場所の名前、2つ目がこのことばです。")
            }
        }
        if let tool = reveal?.style.tool {
            Section {
                Label("遊ぶ人は、はじめから\(tool.emoji) \(tool.name)を持っています。\(tool.usedOnPlace ? "この場所で使うと謎が出ます。" : "持って言葉を唱えると謎が出ます。")", systemImage: "info.circle")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        if let reveal, reveal.style == .keyChest {
            let full = reveal.keySourceCount >= Reveal.maxKeySources
            Section {
                row(icon: "key.fill", title: "部屋に隠す（遊ぶ人が探して拾う）", selected: reveal.keyPlace != nil) {
                    set(reveal.with(keyPlace: .some(reveal.keyPlace == nil ? keyPlaceID() : nil)))
                }
                .disabled(reveal.keyPlace == nil && full)
                if let kp = reveal.keyPlace {
                    let placed = course.place(kp).map { $0.transform != Place.identity } ?? false
                    NavigationLink(value: EditRoute.placement(kp)) {
                        Label(placed ? "カギを置いた場所を直す（AR）" : "カギを部屋に置く（AR）",
                              systemImage: placed ? "checkmark.circle.fill" : "mappin.and.ellipse")
                            .foregroundStyle(placed ? PlayStyle.greenText : PlayStyle.goldText)
                    }
                }
                ForEach(sources, id: \.id) { q in
                    let on = reveal.keyFrom.contains(q.id)
                    row(icon: "puzzlepiece.fill", title: "謎を解くともらえる：" + CreationGuide.location(of: q.id, in: course), selected: on) {
                        let picked = sources.map(\.id).filter { $0 == q.id ? !on : reveal.keyFrom.contains($0) }
                        set(reveal.with(keyFrom: picked))
                    }
                    .disabled(!on && full)
                }
            } header: {
                Text("カギは どこで手に入る？")
            } footer: {
                switch reveal.keySourceCount {
                case 0 where course.propGives("key:\(questionID)"): Text("時刻で変わる物から、カギを拾えます。")
                case 0: Text("1つ以上えらんでね。このままだと宝箱が開きません。").foregroundStyle(PlayStyle.redText)
                case 1: Text(reveal.keyPlace != nil ? "部屋に置いたカギを見つけてタップすると拾えます。拾ったカギは「部屋で使う」で宝箱へ。"
                             : "この謎を解くと、カギがもらえます。")
                default: Text("それぞれで「カギのかけら」が手に入ります。持ち物で \(reveal.keySourceCount)つを合わせると、カギになります。")
                }
            }
        }
    }

    /// カギを隠す置き場所。前に作ったものがあれば使い回す
    private func keyPlaceID() -> String {
        let c = model.course
        let name = questionID == c.finale.id ? "宝箱のカギ" : "\(c.question(questionID)?.title ?? "謎")のカギ"
        if let old = c.places.first(where: { $0.label == name + "の場所" }) { return old.id }
        return model.addPlace(label: name + "の場所")
    }

    private func set(_ reveal: Reveal?) {
        if reveal != nil, model.course.question(questionID)?.place == nil { model.addPlace(forQuestion: questionID) }
        model.update { $0.setReveal(reveal, for: questionID) }
    }

    private func tile(icon: String, title: String, detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title2).foregroundStyle(selected ? .black : PlayStyle.goldText).frame(height: 30)
                Text(title).font(.caption.bold()).foregroundStyle(selected ? .black : .primary).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 74)
            .background(selected ? PlayStyle.gold : Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(detail)
        .accessibilityAddTraits(selected ? .isSelected : [])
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
