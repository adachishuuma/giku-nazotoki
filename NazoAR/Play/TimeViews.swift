import NazoCore
import SwiftUI

// 時間を使う仕掛けの画面：ふしぎな時計・部屋の時間・じわじわ手がかり（決まりは NazoCore の TimeGimmick と RoomTime）

// MARK: - 空の色

extension DayPhase {
    /// カメラの映像にうすく重ねる色（朝は桃色、昼はなし、夕方はオレンジ、夜は紺）
    var tint: Color {
        switch self {
        case .morning: Color(hex: 0xFFB3C7).opacity(0.14)
        case .noon: .clear
        case .evening: Color(hex: 0xFF7A1A).opacity(0.2)
        case .night: Color(hex: 0x0A1550).opacity(0.42)
        }
    }
}

/// 部屋の色が、部屋の時間に合わせてゆっくり変わる
struct DayTint: View {
    var color: Color

    var body: some View {
        color
            .animation(.easeInOut(duration: 1.5), value: color)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - ふしぎな時計

/// 持ち物の時計を氷などに使うと開く、針を進めて決まった時刻に合わせる画面。針を動かすと、氷・影・日付もいっしょに変わる
struct ClockSheet: View {
    var vm: PlayViewModel
    var gimmickID: String
    @State private var hours = 0
    @State private var shake: CGFloat = 0
    @State private var wrong = false

    var body: some View {
        if let g = vm.course.gimmick(gimmickID), case .setClock(let place, let start, let target, let scene) = g.trigger {
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        Text("🕰️ \(scene.object)の 時間を 変える").font(MapPaper.font(.title2)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        SheetCloseButton { vm.sheet = nil }
                    }
                    if let guide = g.guide, !guide.isEmpty {
                        Text(guide).font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background { MapFrame() }
                    }
                    ClockSceneView(scene: scene, start: start, target: target, hours: hours)
                    ClockDial(start: start, hours: $hours).frame(width: 190, height: 190).modifier(ShakeEffect(amount: shake))
                    HStack(spacing: 12) {
                        step("minus", "1時間 もどす", hours > 0) { hours -= 1 }
                        Text(ClockSetting.timeLabel(start + hours)).font(MapPaper.font(.title2)).lineLimit(1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                        step("plus", "1時間 すすめる", hours < ClockSetting.hoursRange.upperBound) { hours += 1 }
                    }
                    Text(wrong ? "…何も 起きない" : "針を 指で 回しても いいよ").font(.footnote.bold())
                        .foregroundStyle(wrong ? MapPaper.red : MapPaper.ink.opacity(0.75))
                    Button("この時刻に する") {
                        if !vm.setClock(place, hours: hours) {
                            wrong = true
                            withAnimation(.linear(duration: 0.4)) { shake += 1 }
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle(color: MapPaper.red))
                }
                .padding(20)
                .foregroundStyle(MapPaper.ink)
            }
            .environment(\.colorScheme, .light)
            .onChange(of: hours) {
                wrong = false
                UISelectionFeedbackGenerator().selectionChanged()
            }
        }
    }

    private func step(_ icon: String, _ label: String, _ enabled: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.25)) { action() } } label: {
            Image(systemName: icon).font(.title2.bold()).foregroundStyle(.white)
                .frame(width: 52, height: 52).background(MapPaper.ink.opacity(enabled ? 1 : 0.3), in: Circle())
        }
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// 針を指で回せる時計。長い針はいつも 12（1 時間ずつ動かす）
struct ClockDial: View {
    var start: Int
    @Binding var hours: Int
    /// 動かせる範囲（start から何時間）。部屋の時刻では、前にも戻せる
    var range: ClosedRange<Int> = 0...ClockSetting.hoursRange.upperBound

    var body: some View {
        GeometryReader { geo in
            let r = min(geo.size.width, geo.size.height) / 2
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                Circle().fill(Color(hex: 0xFFFBEF))
                Circle().strokeBorder(Color(hex: 0xB8860B), lineWidth: 8)
                ForEach(1...12, id: \.self) { n in
                    let a = Double(n) / 12 * 2 * .pi
                    Text("\(n)").font(.system(size: 17, weight: .bold, design: .rounded))
                        .position(x: center.x + sin(a) * r * 0.76, y: center.y - cos(a) * r * 0.76)
                }
                hand(width: 4, length: r * 0.62, color: MapPaper.ink, degrees: 0)
                // 足し続けた角度にして、12 をまたいでも逆に回らないようにする
                hand(width: 8, length: r * 0.42, color: MapPaper.red, degrees: Double(start + hours) * 30)
                Circle().fill(MapPaper.ink).frame(width: 14, height: 14)
            }
            .foregroundStyle(MapPaper.ink)
            .contentShape(Circle())
            .highPriorityGesture(DragGesture(minimumDistance: 4).onChanged { v in turn(to: v.location, center: center) })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("時計")
        .accessibilityValue(ClockSetting.timeLabel(start + hours))
        .accessibilityAdjustableAction { d in hours = min(max(hours + (d == .increment ? 1 : -1), range.lowerBound), range.upperBound) }
    }

    private func hand(width: CGFloat, length: CGFloat, color: Color, degrees: Double) -> some View {
        Capsule().fill(color).frame(width: width, height: length).offset(y: -length / 2).rotationEffect(.degrees(degrees))
    }

    /// 指のさす数字へ、近いほうの回り方で動かす
    private func turn(to p: CGPoint, center: CGPoint) {
        let angle = atan2(p.x - center.x, center.y - p.y)
        let pointed = Int((angle / (2 * .pi) * 12).rounded()) + 12
        let diff = (((pointed - (start + hours)) % 12) + 18) % 12 - 6
        let next = min(max(hours + diff, range.lowerBound), range.upperBound)
        if next != hours { withAnimation(.easeOut(duration: 0.15)) { hours = next } }
    }
}

/// 針といっしょに変わるもの
struct ClockSceneView: View {
    var scene: ClockScene
    var start: Int
    var target: Int
    var hours: Int

    var body: some View {
        VStack(spacing: 6) {
            Group {
                switch scene {
                case .ice: ice
                case .shadow: shadow
                case .date: date
                }
            }
            .frame(height: 104)
            Text(caption).font(.caption.bold())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption)
    }

    private var caption: String {
        switch scene {
        case .ice: hours == 0 ? "カチコチの 氷" : hours < target ? "だんだん とけてきた" : hours == target ? "ぜんぶ とけた！" : "水も かわいて しまった…"
        case .shadow: hours > 11 ? "日が しずんで、影が 見えない" : hours == target ? "影が ★に とどいた！" : "影が 動いている"
        case .date: start + hours < 24 ? "きょう" : "日付が 変わった！"
        }
    }

    private var ice: some View {
        let left = max(0, 1 - Double(hours) / Double(target))
        return ZStack(alignment: .bottom) {
            // 水たまり：とけるほど広がり、時間がたちすぎると かわく
            Ellipse().fill(Color(hex: 0x6EC6F5).opacity(0.55)).frame(width: 60 + 90 * (1 - left), height: 18)
                .opacity(hours == 0 || hours > target ? 0 : 1)
            if hours <= target { Text("📜").font(.system(size: 34)).padding(.bottom, 8).opacity(1 - left * 0.75) }
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(colors: [.white.opacity(0.9), Color(hex: 0x8FD6FF).opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white, lineWidth: 2))
                .frame(width: 30 + 60 * left, height: 90 * left)
                .opacity(left == 0 ? 0 : 0.85)
                .padding(.bottom, 6)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    /// 日時計：影が 1 時間に 1 めもり、右へ動く
    private var shadow: some View {
        Canvas { ctx, size in
            let base = CGPoint(x: size.width / 2, y: size.height - 8), r = size.height - 24
            func point(_ h: Int, _ d: CGFloat) -> CGPoint {
                let a = Double.pi * (1 - Double(h) / 11)
                return CGPoint(x: base.x + cos(a) * d, y: base.y - sin(a) * d)
            }
            for h in 0...11 {
                if h == target {
                    ctx.draw(Text("★").font(.system(size: 18)).foregroundColor(MapPaper.red), at: point(h, r + 8))
                } else {
                    let p = point(h, r + 6)
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)), with: .color(MapPaper.ink.opacity(0.5)))
                }
            }
            if hours <= 11 {
                var line = Path()
                line.move(to: base)
                line.addLine(to: point(hours, r - 4))
                ctx.stroke(line, with: .color(.black.opacity(0.5)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
            }
            ctx.fill(Path(ellipseIn: CGRect(x: base.x - 8, y: base.y - 8, width: 16, height: 16)), with: .color(Color(hex: 0xB8860B)))
        }
        .frame(width: 220)
    }

    /// 日めくり：0 時を越えると、次の日の紙になる
    private var date: some View {
        let next = start + hours >= 24
        let hour = (start + hours) % 24
        return HStack(spacing: 18) {
            VStack(spacing: 0) {
                Text(next ? "あした" : "きょう").font(.caption.bold()).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 3).background(MapPaper.red)
                Text(next ? "2" : "1").font(.system(size: 40, weight: .bold, design: .rounded)).frame(maxHeight: .infinity)
            }
            .frame(width: 78, height: 88)
            .background(.white, in: RoundedRectangle(cornerRadius: 8))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .shadow(radius: 2)
            .id(next)
            .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .top).combined(with: .opacity)))
            Text((6..<18).contains(hour) ? "☀️" : "🌙").font(.system(size: 48))
        }
    }
}

// MARK: - 部屋の時刻

extension Course {
    /// 部屋の時間の絵文字（時刻なら空、時代なら 過去・いま・未来）
    func timeEmoji(_ t: Int) -> String {
        guard let eras else { return DayPhase.at(hour: t).emoji }
        let year = eras.indices.contains(t) ? eras[t] : 0
        return year < 0 ? "🏛️" : year == 0 ? "🏠" : "🚀"
    }

    /// 部屋にうすく重ねる色（過去はセピア、いまはなし、未来は青）
    func timeTint(_ t: Int) -> Color {
        guard let eras else { return DayPhase.at(hour: t).tint }
        let year = eras.indices.contains(t) ? eras[t] : 0
        return year < 0 ? Color(hex: 0xA86A1E).opacity(0.25) : year == 0 ? .clear : Color(hex: 0x1E6BFF).opacity(0.18)
    }
}

/// 部屋の今の時間の札
struct RoomTimeBadge: View {
    var course: Course
    var time: Int

    var body: some View {
        Text("\(course.timeEmoji(time)) \(course.timeLabel(time))")
            .font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            .padding(.horizontal, 14).frame(height: 30)
            .background(PlayStyle.badgeBackground, in: Capsule())
            .contentTransition(.numericText())
            .animation(.easeInOut, value: time)
            .accessibilityLabel("部屋の時間は \(course.timeLabel(time))")
    }
}

/// 時計をすぐ開くボタン。時間で変わる部屋のときだけ、操作バーの右上に出す。知らせている間は金色に光って動く
struct RoomClockButton: View {
    static let size: CGFloat = 60
    var vm: PlayViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let guiding = vm.clockPopup != nil
        Button { vm.openRoomClock() } label: {
            VStack(spacing: 0) {
                Text("🕰️").font(.system(size: 26))
                Text("時計").font(.system(size: 11, weight: .bold)).foregroundStyle(MapPaper.ink)
            }
            .frame(width: Self.size, height: Self.size)
            .background(MapPaper.base, in: Circle())
            .overlay(Circle().strokeBorder(guiding ? PlayStyle.gold : MapPaper.ink.opacity(0.6), lineWidth: guiding ? 4 : 1.5))
            .shadow(color: guiding ? PlayStyle.gold : .clear, radius: 10)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .phaseAnimator([false, true]) { view, up in
            view.scaleEffect(guiding && up && !reduceMotion ? 1.12 : 1)
        } animation: { _ in .easeInOut(duration: 0.5) }
        .accessibilityLabel("時計")
        .accessibilityHint("部屋の時間を変える")
    }
}

/// 時計で、部屋全体の時刻を変える画面。何度でも、前にも後ろにも動かせる
struct RoomClockSheet: View {
    var vm: PlayViewModel
    /// 今の時刻から何時間 動かしたか
    @State private var hours = 0

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Text("🕰️ 部屋の 時間を 変える").font(MapPaper.font(.title2)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    SheetCloseButton { vm.sheet = nil }
                }
                if vm.course.eras != nil { eras } else { clock }
            }
            .padding(20)
            .foregroundStyle(MapPaper.ink)
        }
        .environment(\.colorScheme, .light)
        .onChange(of: hours) { UISelectionFeedbackGenerator().selectionChanged() }
    }

    @ViewBuilder private var clock: some View {
        let start = vm.roomHour ?? 0
        let phase = DayPhase.at(hour: start + hours)
        Text("時刻が 変わると、部屋の 物も 変わるかも…").font(.subheadline.bold())
            .frame(maxWidth: .infinity, alignment: .leading)
        HStack(spacing: 10) {
            Text(phase.emoji).font(.system(size: 44))
            Text(phase.label).font(MapPaper.font(.title2))
        }
        .frame(maxWidth: .infinity, minHeight: 72)
        .background(sky(phase), in: RoundedRectangle(cornerRadius: 14))
        .foregroundStyle(phase == .night ? .white : MapPaper.ink)
        .animation(.easeInOut(duration: 0.4), value: phase)
        .accessibilityElement(children: .combine)
        ClockDial(start: start, hours: $hours, range: -240...240).frame(width: 210, height: 210)
        HStack(spacing: 12) {
            step("minus", "1時間 もどす", -1)
            Text(ClockSetting.timeLabel(start + hours)).font(MapPaper.font(.title2)).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
            step("plus", "1時間 すすめる", 1)
        }
        Text("針を 指で 回しても いいよ。何回でも 変えられるよ").font(.footnote.bold()).foregroundStyle(MapPaper.ink.opacity(0.75))
        Button("この時刻に する") { vm.setRoomHour(start + hours) }
            .buttonStyle(PrimaryButtonStyle(color: MapPaper.red))
    }

    /// 時代を選ぶ。押すとすぐ変わる
    @ViewBuilder private var eras: some View {
        Text("昔に したことは、未来に のこるかも…").font(.subheadline.bold())
            .frame(maxWidth: .infinity, alignment: .leading)
        ForEach(Array(vm.course.timeValues), id: \.self) { t in
            let here = t == vm.roomHour
            Button { vm.setRoomHour(t) } label: {
                HStack(spacing: 14) {
                    Text(vm.course.timeEmoji(t)).font(.system(size: 30))
                    Text(vm.course.timeLabel(t)).font(MapPaper.font(.title2))
                    Spacer()
                    if here { Text("ここにいる").font(.footnote.bold()) }
                }
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: 64)
                .foregroundStyle(here ? .white : MapPaper.ink)
                .background(here ? MapPaper.red : .white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(MapPaper.ink.opacity(0.4)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(here)
        }
    }

    private func sky(_ p: DayPhase) -> Color {
        switch p {
        case .morning: Color(hex: 0xFFD3DE)
        case .noon: Color(hex: 0xBFE6FF)
        case .evening: Color(hex: 0xFFB877)
        case .night: Color(hex: 0x1B2560)
        }
    }

    private func step(_ icon: String, _ label: String, _ by: Int) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.25)) { hours += by } } label: {
            Image(systemName: icon).font(.title2.bold()).foregroundStyle(.white)
                .frame(width: 52, height: 52).background(MapPaper.ink, in: Circle())
        }
        .accessibilityLabel(label)
    }
}

// MARK: - じわじわ手がかり

/// 謎カードの中の手がかり。時間がたつほど増えるが、早く解くほど星が多い
struct TimedCluePanel: View {
    var vm: PlayViewModel
    var questionID: String

    var body: some View {
        let clues = vm.engine.clues(for: questionID, in: vm.state)
        let stars = vm.engine.stars(for: questionID, in: vm.state) ?? 1
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("じわじわ手がかり", systemImage: "hourglass").font(.subheadline.bold())
                Spacer()
                StarRow(count: stars)
            }
            ForEach(clues.indices, id: \.self) { i in
                Text("・\(clues[i])").font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
            if let left = vm.engine.nextClue(for: questionID, in: vm.state, elapsed: vm.save.elapsed) {
                Text("次の手がかりまで \(Int(left.rounded(.up)))秒").font(.footnote.bold()).monospacedDigit()
                Text("待つと 手がかりが ふえる。早く解くと 星が 多い。").font(.caption).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("手がかりは これで 全部").font(.caption)
            }
        }
        .animation(.easeIn(duration: 0.8), value: clues)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MapPaper.ink.opacity(0.4)))
    }
}

struct StarRow: View {
    var count: Int
    var size: CGFloat = 15

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: i < count ? "star.fill" : "star").font(.system(size: size))
                    .foregroundStyle(i < count ? Color(hex: 0xC98500) : .gray)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("星 \(count)こ")
    }
}
