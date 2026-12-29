import NazoCore
import SwiftUI

// 作る画面の、時間を使う仕掛けの設定（決まりは NazoCore の TimeGimmick）

/// 「時計」の出し方を選んだときの設定
struct RevealTimeSettings: View {
    var reveal: Reveal
    var course: Course
    var set: (Reveal) -> Void

    var body: some View {
        switch reveal.style {
        case .clock:
            let c = reveal.clock
            Section {
                Picker("部屋に置く物", selection: Binding(
                    get: { c.scene }, set: { set(reveal.with(clock: ClockSetting(start: c.start, hours: c.hours, scene: $0))) }
                )) { ForEach(ClockScene.allCases, id: \.self) { Text("\($0.emoji) \($0.label)").tag($0) } }
                if course.roomStart == nil {
                    Picker("はじめの時刻", selection: Binding(
                        get: { c.start }, set: { set(reveal.with(clock: ClockSetting(start: $0, hours: c.hours, scene: c.scene))) }
                    )) { ForEach(ClockSetting.startRange, id: \.self) { Text(ClockSetting.timeLabel($0)).tag($0) } }
                }
                Stepper("\(c.hours)時間後 が 当たり", value: Binding(
                    get: { c.hours }, set: { set(reveal.with(clock: ClockSetting(start: c.start, hours: $0, scene: c.scene))) }
                ), in: c.scene.hours)
            } header: {
                Text("時計の決まり")
            } footer: {
                Text("部屋には\(c.scene.emoji) \(c.scene.object)が 置かれます。遊ぶ人が 持ち物の🕰️時計を使い、針を「\(ClockSetting.timeLabel(c.start + c.hours))」に 合わせると、謎が出ます。\n遊ぶ人に見えることば：「\(reveal.guide)」")
            }
        default:
            if course.roomStart != nil { hoursSection }
        }
    }
}

extension RevealTimeSettings {
    /// どの出し方にも付けられる「この時刻の間だけ」
    private var hoursSection: some View {
        Section {
            Toggle("決まった時間だけ 動く", isOn: Binding(
                get: { reveal.hours != nil }, set: { set(reveal.with(hours: .some($0 ? course.exampleHours : nil))) }
            ))
            if let h = reveal.hours { HoursPicker(course: course, hours: h) { set(reveal.with(hours: .some($0))) } }
        } header: {
            Text("部屋の時間")
        } footer: {
            if let h = reveal.hours {
                Text("遊ぶ人が 時計で 部屋を「\(course.timeLabel(h))」に している間だけ 動きます。「なぞめいたことば」に、いつなのかの 手がかりを 入れておくと 親切だよ。")
            } else {
                Text(course.eras == nil ? "オンにすると、「夜だけ こすれる」のように、時刻を 考える謎になります。" : "オンにすると、「100年後だけ 見つかる」のように、時代を 考える謎になります。")
            }
        }
    }
}

extension Course {
    /// 「決まった時間だけ」のはじめの例（時刻なら夜、時代ならいちばん昔）
    var exampleHours: RoomHours { eras == nil ? RoomHours(18, 5) : RoomHours(0, 0) }
    /// 道具でもメモでもないアイテム
    var plainItems: [ItemDef] { items.filter { ToolKind(itemID: $0.id) == nil && !Course.isMemo($0.id) } }
}

/// 部屋の時間（時刻か時代）を 1 つ選ぶ欄
struct HourPicker: View {
    var course: Course
    var title: String
    var hour: Int
    /// 選べない時間（ほかで使っている時間）
    var except: Set<Int> = []
    var set: (Int) -> Void

    var body: some View {
        Picker(title, selection: Binding(get: { hour }, set: { set($0) })) {
            ForEach(course.timeValues.filter { $0 == hour || !except.contains($0) }, id: \.self) { Text(course.timeLabel($0)).tag($0) }
        }
    }
}

/// 「いつから・いつまで」。時代は、前後がさかさまにならないようにそろえる
struct HoursPicker: View {
    var course: Course
    var hours: RoomHours
    var set: (RoomHours) -> Void

    var body: some View {
        HourPicker(course: course, title: "いつから", hour: hours.from) { set(RoomHours($0, course.eras == nil ? hours.to : max($0, hours.to))) }
        HourPicker(course: course, title: "いつまで", hour: hours.to) { set(RoomHours(course.eras == nil ? hours.from : min($0, hours.from), $0)) }
    }
}

/// じわじわ手がかり：カードを開いてから、時間がたつごとに 1 つずつ増える
struct TimedClueSection: View {
    var model: EditorModel
    var questionID: String

    var body: some View {
        let clues = model.course.timedClues(of: questionID)
        let answer = model.course.question(questionID)?.answers.first ?? ""
        Section {
            Toggle(isOn: Binding(
                get: { clues != nil },
                set: { set($0 ? .suggested(for: answer) : nil) }
            )) { Label("時間がたつと 手がかりがふえる", systemImage: "hourglass") }
            if let clues {
                ForEach(clues.texts.indices, id: \.self) { i in
                    HStack {
                        Text("\(i + 1)").font(.subheadline.bold()).foregroundStyle(PlayStyle.goldText)
                        let shown = TimedClues.expand(clues.texts[i], answer: answer)
                        if shown != clues.texts[i] {
                            Text(shown).frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            TextField("手がかりを書いてね", text: Binding(
                                get: { let now = model.course.timedClues(of: questionID)?.texts ?? []; return now.indices.contains(i) ? now[i] : "" },
                                set: { v in edit { if $0.texts.indices.contains(i) { $0.texts[i] = v } } }
                            ), axis: .vertical)
                            .lineLimit(1...3)
                        }
                        Button(role: .destructive) { edit { $0.texts.remove(at: i) } } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("手がかり\(i + 1)を消す")
                    }
                }
                if clues.texts.count < TimedClues.maxCount {
                    Menu {
                        ForEach([TimedClues.countToken, TimedClues.firstToken, TimedClues.lastToken].filter { !clues.texts.contains($0) }, id: \.self) { t in
                            Button(TimedClues.expand(t, answer: answer)) { edit { $0.texts.append(t) } }
                        }
                        Button("自分で書く") { edit { $0.texts.append("") } }
                    } label: { Label("手がかりを足す", systemImage: "plus.circle.fill") }
                }
                Picker("ふえる間かく", selection: Binding(get: { clues.seconds }, set: { v in edit { $0.seconds = v } })) {
                    ForEach(Set(TimedClues.secondsChoices + [clues.seconds]).sorted(), id: \.self) { Text("\($0)秒ごと").tag($0) }
                }
            }
        } header: {
            Text("じわじわ手がかり")
        } footer: {
            Text(clues == nil ? "カードを開いてから 時間がたつと、手がかりが 1つずつ 出てきます。むずかしい謎に おすすめ。"
                 : "上から順に出ます。手がかりを見るほど もらえる星が へるので、「待つか、今 解くか」を 考える謎になります。")
        }
    }

    private func set(_ clues: TimedClues?) { model.update { $0.setTimedClues(clues, for: questionID) } }

    /// 最後の 1 つを消したら、手がかりなしに戻る
    private func edit(_ change: (inout TimedClues) -> Void) {
        guard var c = model.course.timedClues(of: questionID) else { return }
        change(&c)
        set(c)
    }
}
