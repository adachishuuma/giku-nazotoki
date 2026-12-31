import NazoCore
import SwiftUI

/// 遊ぶ画面の土台。AR は 1 枚だけで、段階とシートで出し分ける（play-screens.md 1 章）。
struct PlayRootView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Bindable var vm: PlayViewModel
    /// 遊ぶ画面を閉じる（出した側が playing = nil にする）。dismiss だけに頼ると閉じないことがあるため
    var onExit: (() -> Void)? = nil

    var body: some View {
        ZStack {
            switch vm.phase {
            case .start:
                StartView(vm: vm, onClose: close)
            case .cleared:
                ClearView(vm: vm, onClose: close)
            case .timeUp:
                TimeUpView(vm: vm, onClose: close)
            case .gameOver:
                GameOverView(vm: vm, onClose: close)
            default:
                playLayer
            }
        }
        .sheet(item: $vm.sheet, onDismiss: {
            if vm.phase == .paused { vm.resume() } else { vm.sheetClosed() }
        }) { sheet in
            Group {
            switch sheet {
            case .question(let id):
                QuestionSheet(vm: vm, questionID: id)
                    // 暗号の紙は背が高いので、はじめから大きく開く
                    .presentationDetents(vm.displayQuestion(id)?.prompt.puzzle == nil && vm.answerSheet(id) == nil ? [.medium, .large] : [.large])
            case .inventory:
                InventorySheet(vm: vm)
                    .presentationDetents([.large])
            case .hint(let id):
                HintSheet(vm: vm, questionID: id)
                    .presentationDetents([.medium, .large])
            case .memo:
                MemoSheet(vm: vm)
                    .presentationDetents([.large])
                    // ノートに書く指の動きで、シートが閉じないように
                    .interactiveDismissDisabled(vm.memoTab == .note)
            case .pause:
                PauseSheet(vm: vm, onQuit: close)
                    .presentationDetents([.medium, .large])
            case .note(let id):
                NoteSheet(vm: vm, itemID: id)
                    .presentationDetents([.medium])
            case .photos:
                PhotosSheet(vm: vm)
                    .presentationDetents([.large])
            case .clock(let id):
                ClockSheet(vm: vm, gimmickID: id)
                    .presentationDetents([.large])
            case .roomClock:
                RoomClockSheet(vm: vm)
                    .presentationDetents([.large])
            }
            }
            // 後ろのカメラ映像が透けると文字が読みにくいので、透けない背景にする
            .presentationBackground {
                switch sheet {
                case .question, .clock, .roomClock: MapPaper()
                default: Color(.systemBackground)
                }
            }
            // 後ろの画面とそろえる。違うままだと、ホームボタンのある iPhone でシートを引き上げたときに画面が固まる
            .statusBarHidden()
        }
        .alert("写真が いっぱい。古い写真から 消しますか？", isPresented: $vm.askPhotoLimit) {
            Button("古い順に消して撮る", role: .destructive) { vm.deleteOldestAndShoot() }
            Button("やめる", role: .cancel) {}
        }
        .alert("保存できませんでした。もう一度試してね", isPresented: Binding(
            get: { vm.saveError != nil }, set: { if !$0 { vm.saveError = nil } }
        )) { Button("OK") {} }
        .statusBarHidden(vm.phase != .start)
        // 拡声器を持っている間だけ、マイクを使う
        .onChange(of: vm.wantsVoice) { vm.syncVoice(active: scenePhase != .background) }
        // 許可の窓が出ている間（inactive）は止めない
        .onChange(of: scenePhase) { vm.syncVoice(active: scenePhase != .background) }
        .onDisappear { vm.voice.stop() }
    }

    private func close() {
        vm.stop()
        let exit = { if let onExit { onExit() } else { dismiss() } }
        if vm.sheet != nil {
            // シートが出ていたら、閉じ終わってから遊ぶ画面を閉じる（同時だと閉じないことがある）
            vm.sheet = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(400))
                exit()
            }
        } else {
            exit()
        }
    }

    // MARK: AR 画面（2・3・6〜9・11・14）

    private var playLayer: some View {
        ZStack {
            // 1. AR（試しモードではボタンの盤）
            if vm.isTrial {
                TrialBoardView(vm: vm)
            } else {
                ARContainerView(controller: vm.ar)
                    .ignoresSafeArea()
                    // カメラのアップ：画面の真ん中を大きく見せる（撮る写真も同じ範囲になる）
                    .scaleEffect(vm.cameraMode ? vm.zoom : 1)
                if vm.cameraMode {
                    // 2 本指で広げる・つまむとアップ・もどす（カメラモードでは部屋の物は反応しないので、上にかぶせてよい）
                    ZoomPinchLayer(vm: vm)
                }
            }

            if vm.phase == .aligning || vm.phase == .alignFailed {
                AlignOverlay(vm: vm, onClose: close)
            } else {
                // 部屋の時間に合わせて、色が変わる
                if let hour = vm.roomHour { DayTint(color: vm.course.timeTint(hour)) }
                // ブラックライト：画面のふちが紫に光る
                UVFlash(trigger: vm.uvFlash)
                // 空中ペン：指で画面に線を描く（2D）
                PenCanvas(vm: vm)
                // 2. 照準（カメラモードでは、代わりに写る範囲の枠）
                if vm.cameraMode {
                    CameraFrame()
                } else if !vm.isTrial {
                    Crosshair(active: vm.ar.lookingAt != nil, sensing: vm.ar.sensing)
                }
                // 4. 状態欄と操作バー
                VStack(spacing: 8) {
                    PlayHUD(vm: vm)
                    if let hour = vm.roomHour { RoomTimeBadge(course: vm.course, time: hour) }
                    // 5. お知らせ
                    if let b = vm.banner {
                        BannerView(text: b.text)
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .id(b.id)
                    }
                    // 次にやること
                    if let p = vm.nextPopup, !vm.cameraMode {
                        NextStepPopup(text: p.text) { vm.closeNextPopup() }
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                            .id(p.id)
                    } else if let p = vm.clockPopup, !vm.cameraMode {
                        NextStepPopup(title: "🕰️ 時間で 変わる部屋", text: p.text, hint: "時計を開く") { vm.openRoomClock() }
                            .transition(.scale(scale: 0.85).combined(with: .opacity))
                            .id(p.id)
                    }
                    Spacer()
                    if let msg = vm.trackingMessage {
                        Badge(text: msg)
                            .padding(.bottom, 8)
                    }
                    if vm.cameraMode {
                        Badge(text: "📷 カメラ　\(vm.photos.count) / \(maxPhotos) 枚")
                        CameraBar(vm: vm)
                    } else if vm.heldItem != nil {
                        HeldItemBar(vm: vm)
                    } else {
                        ZStack(alignment: .bottomTrailing) {
                            PaperButton(vm: vm)
                                .frame(maxWidth: .infinity)
                                // 時計のボタンと重ならないように、両側を空ける
                                .padding(.horizontal, vm.showsClockButton ? RoomClockButton.size + 6 : 0)
                            if vm.showsClockButton { RoomClockButton(vm: vm) }
                        }
                        PlayActionBar(vm: vm)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .animation(.easeInOut(duration: 0.25), value: vm.banner)
                .animation(.spring(duration: 0.35), value: vm.nextPopup)
                .animation(.spring(duration: 0.35), value: vm.clockPopup)
                .animation(.easeInOut(duration: 0.25), value: vm.showMapTip)

                if vm.showMagnifier, let text = vm.magnifyText {
                    Magnifier(text: text)
                }
                // 6. 正解の表示
                if let id = vm.correct {
                    CorrectOverlay(vm: vm, questionID: id)
                }
                ShutterFlash(trigger: vm.shutterFlash)
                // 画面20 そろった瞬間
                if let id = vm.alignedPhoto {
                    AlignedOverlay(vm: vm, photoID: id)
                }
                // 画面21 閉じ込めた・放した
                if let show = vm.captureShow {
                    CaptureOverlay(vm: vm, show: show)
                        .transition(.opacity)
                }
            }
        }
    }
}

// MARK: - 状態欄（上）

struct PlayHUD: View {
    var vm: PlayViewModel

    var body: some View {
        HStack(spacing: 6) {
            Badge(text: vm.turnLabel)
            ForEach(vm.statusBadges, id: \.self) { Badge(text: $0) }
            Spacer(minLength: 4)
            if let turn = vm.currentTurn {
                HStack(spacing: 3) {
                    ForEach(turn.questions, id: \.id) { q in
                        let solved = vm.state.isSolved(q.id)
                        let open = vm.engine.isAvailable(q.id, in: vm.state)
                        Capsule()
                            .fill(solved ? PlayStyle.green : open ? PlayStyle.gold : .white.opacity(0.4))
                            .frame(width: 14, height: 6)
                            .overlay { if solved { Text("✓").font(.system(size: 6, weight: .bold)).foregroundStyle(.white) } }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(turn.questions.count) 問のうち \(turn.questions.filter { vm.state.isSolved($0.id) }.count) 問 解けた")
                Spacer(minLength: 4)
            }
            timeBadge
        }
        .frame(height: 28)
    }

    @ViewBuilder private var timeBadge: some View {
        if let left = vm.remainingSeconds {
            let color: Color = left <= 180 ? PlayStyle.red : PlayStyle.gold
            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                let blink = left <= 60 && Int(ctx.date.timeIntervalSince1970 * 2) % 2 == 0
                Badge(text: "⏱ \(vm.remainingText)", color: color.opacity(blink ? 0.4 : 1),
                      textColor: left <= 180 ? .white : .black)
            }
        } else {
            Badge(text: "⏱ \(vm.remainingText)")
        }
    }
}

// MARK: - 問題用紙

/// 今のターンの問題用紙を開くボタン。操作バーのすぐ上に、いつも出しておく。教えたいときは吹き出しを付ける
struct PaperButton: View {
    var vm: PlayViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bounce = false

    var body: some View {
        if let turn = vm.currentPaper {
            // 吹き出しは一度に 1 つだけ（地図の吹き出しが消えてから出す）
            let tip = vm.showMapTip ? nil : vm.paperTip
            VStack(spacing: 0) {
                if let tip {
                    VStack(spacing: 0) {
                        Text(tip).font(.subheadline.bold()).foregroundStyle(.black)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(.white, in: RoundedRectangle(cornerRadius: 12))
                        Image(systemName: "arrowtriangle.down.fill").font(.system(size: 13)).foregroundStyle(.white)
                            .offset(y: -3)
                    }
                    .offset(y: bounce ? -5 : 0)
                    .onAppear {
                        guard !reduceMotion else { return }
                        withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { bounce = true }
                    }
                    .onDisappear { bounce = false }
                    .accessibilityHidden(true)
                }
                Button { vm.open(.question(turn.id)) } label: {
                    Label("\(turn.title)の問題用紙", systemImage: "doc.text.fill")
                        .font(.system(size: 15, weight: .bold))
                        .lineLimit(1)
                        .foregroundStyle(MapPaper.ink)
                        .padding(.horizontal, 18)
                        .frame(minHeight: PlayStyle.minTap)
                        .background(MapPaper.base, in: Capsule())
                        .overlay(Capsule().strokeBorder(tip == nil ? MapPaper.ink.opacity(0.6) : PlayStyle.gold, lineWidth: tip == nil ? 1.5 : 3))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityHint(tip ?? "")
            }
        }
    }
}

// MARK: - 操作バー（下）

struct PlayActionBar: View {
    var vm: PlayViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if vm.showMapTip { mapTip }
            bar
        }
    }

    /// 地図のボタンを指す吹き出し。押しても地図が開く
    private var mapTip: some View {
        // バーと同じ数の幅に分けて、矢印を地図のボタンの真上にそろえる
        let peeking = !(vm.isTrial ? vm.trialPeeking == nil : vm.ar.peeking.isEmpty)
        let mapIndex = peeking ? 2 : 1
        let count = 6 + (peeking ? 1 : 0) + (vm.hasCamera ? 1 : 0)
        return Button { vm.openMemo(.map) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text("次やることは地図で確認できるよ")
                    .font(.subheadline.bold())
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(.white, in: RoundedRectangle(cornerRadius: 12))
                HStack(spacing: 0) {
                    ForEach(0..<count, id: \.self) { i in
                        Image(systemName: "arrowtriangle.down.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.white)
                            .opacity(i == mapIndex ? 1 : 0)
                            .frame(maxWidth: .infinity)
                    }
                }
                .offset(y: -3)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("地図を開く")
        .transition(.opacity)
    }

    private var bar: some View {
        HStack(spacing: 0) {
            if let p = vm.isTrial ? vm.trialPeeking : vm.ar.peeking.first {
                barButton("✋", "拾う") { vm.isTrial ? vm.trialTap(p) : vm.tapped(p) }
            }
            barButton("🎒", "持ち物", dot: vm.newItemDot) {
                vm.newItemDot = false
                vm.open(.inventory)
            }
            // 空中ペンなどの道具は、持ち物から取り出す（朝陽）
            barButton("🗺️", "地図") { vm.openMemo(.map) }
            barButton("✅", "こたえ") { vm.openMemo(.answers) }
            barButton("📓", "ノート") { vm.openMemo(.note) }
            if vm.hasCamera {
                barButton("📷", "カメラ") { vm.enterCamera() }
            }
            barButton("💡", "ヒント") { vm.open(.hint(nil)) }
            barButton("☰", "メニュー") { vm.pause() }
        }
        .padding(.vertical, 6)
        .background(PlayStyle.barBackground, in: RoundedRectangle(cornerRadius: PlayStyle.barRadius))
        .padding(.horizontal, -2)
    }

    private func barButton(_ icon: String, _ label: String, dot: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(icon).font(.system(size: 20))
                Text(label).font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: PlayStyle.minTap)
            .contentShape(Rectangle())
            .overlay(alignment: .topTrailing) {
                if dot { Circle().fill(PlayStyle.gold).frame(width: 9, height: 9).offset(x: -18, y: 2) }
            }
        }
        .accessibilityLabel(label)
    }
}

/// 部屋の物に使う（画面11）：アイテムを手に持っている間の操作バー
struct HeldItemBar: View {
    var vm: PlayViewModel
    @State private var drag: CGSize = .zero

    var body: some View {
        let photo = vm.isPhoto(vm.heldItem)
        let item = photo ? ItemDef(id: vm.heldItem ?? "", name: "写真", icon: "🖼️") : vm.heldItem.flatMap { vm.course.item($0) }
        VStack(alignment: .trailing, spacing: 10) {
            if vm.penMode {
                // 空中ペンは、画面に指で描く。ドラッグして使う絵は出さない
                if !vm.penStrokes.isEmpty {
                    Button("線を消す") { vm.clearPen() }
                        .font(.system(size: 14, weight: .bold))
                        .buttonStyle(TextButtonStyle(color: PlayStyle.gold))
                        .padding(.horizontal, 12)
                        .background(PlayStyle.barBackground, in: Capsule())
                }
            } else if vm.holdsMegaphone {
                MegaphonePanel(vm: vm)
            } else if !vm.isTrial {
                Text(item?.icon ?? "📦")
                    .font(.system(size: 40))
                    .frame(width: 56, height: 56)
                    .background(.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 14))
                    .offset(drag)
                    .gesture(
                        DragGesture(coordinateSpace: .global)
                            .onChanged { drag = $0.translation }
                            .onEnded { v in
                                vm.drop(at: v.location)
                                withAnimation { drag = .zero }
                            }
                    )
                    .accessibilityLabel("\(item?.name ?? "")を部屋の物へドラッグ")
            }
            HStack {
                Text("\(item?.icon ?? "") \(item?.name ?? "")を持っている")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Button("やめる") { vm.heldItem = nil }
                    .font(.system(size: 14, weight: .bold))
                    .buttonStyle(TextButtonStyle(color: PlayStyle.gold))
            }
            .padding(.horizontal, 14)
            .background(PlayStyle.barBackground, in: RoundedRectangle(cornerRadius: PlayStyle.barRadius))
        }
        .onAppear {
            if vm.penMode {
                vm.enqueueBanner("指で 画面に 線を描こう。光を なぞると 結べるよ")
            } else if vm.holdsMegaphone {
                if !vm.isTrial { vm.enqueueBanner("拡声器に むかって、ことばを 声に出してみよう") }
            } else if let item {
                vm.enqueueBanner(vm.isTrial ? "\(item.name)を使う場所を選んでね" : "\(item.name)を部屋の物へドラッグ")
            }
        }
    }
}

/// 拡声器を持っている間：聞いているしるし・声の大きさ・聞こえたことば。試しモードでは文字を打って試す
struct MegaphonePanel: View {
    var vm: PlayViewModel
    @State private var typed = ""

    var body: some View {
        Group {
            if vm.isTrial {
                typeRow
            } else {
                switch vm.voice.status {
                case .off, .preparing:
                    HStack(spacing: 10) {
                        ProgressView().tint(.white)
                        Text("マイクを 準備しています…")
                    }
                case .listening:
                    HStack(spacing: 10) {
                        Image(systemName: "mic.fill").foregroundStyle(PlayStyle.red)
                        VoiceBars(level: vm.voice.level)
                        Text(vm.voice.heard.isEmpty ? "聞いています… 声に出してみよう" : "「\(vm.voice.heard)」")
                            .lineLimit(1)
                            // 長いときは、いま言ったばかりの後ろの方を見せる
                            .truncationMode(.head)
                    }
                    .accessibilityElement(children: .combine)
                case .failed(let reason, let settings):
                    VStack(alignment: .leading, spacing: 6) {
                        Text(reason).fixedSize(horizontal: false, vertical: true)
                        if settings, let url = URL(string: UIApplication.openSettingsURLString) {
                            Link("設定を開く", destination: url).foregroundStyle(PlayStyle.gold)
                        }
                        // マイクが使えなくても先へ進めるように、文字でも唱えられる
                        typeRow
                    }
                }
            }
        }
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PlayStyle.barBackground, in: RoundedRectangle(cornerRadius: PlayStyle.barRadius))
    }

    private var typeRow: some View {
        HStack {
            TextField("", text: $typed, prompt: Text("唱える言葉を 文字で書く").foregroundStyle(.gray))
                .textFieldStyle(.roundedBorder)
                .environment(\.colorScheme, .light)
                .foregroundStyle(.black)
                .onSubmit(say)
            Button("唱える", action: say).buttonStyle(.borderedProminent).tint(PlayStyle.blue)
        }
    }

    private func say() {
        guard !typed.isEmpty else { return }
        vm.speak([typed])
        typed = ""
    }
}

/// 声の大きさで伸び縮みする棒
struct VoiceBars: View {
    var level: Double

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array([0.5, 0.8, 1, 0.7, 0.4].enumerated()), id: \.offset) { _, weight in
                Capsule().fill(PlayStyle.gold).frame(width: 4, height: 5 + 21 * level * weight)
            }
        }
        .frame(height: 26)
        .animation(.easeOut(duration: 0.12), value: level)
        .accessibilityHidden(true)
    }
}

// MARK: - お知らせ

struct BannerView: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(PlayStyle.barBackground, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// 「次は「小問B」を探そう！」のポップアップ。少したつと消える。押しても消える
struct NextStepPopup: View {
    var title = "つぎに やること"
    var text: String
    var hint = "閉じる"
    var onClose: () -> Void

    var body: some View {
        Button(action: onClose) {
            VStack(spacing: 4) {
                Text(title).font(.caption.bold()).foregroundStyle(MapPaper.red)
                Text(text)
                    .font(.title3.bold())
                    .foregroundStyle(MapPaper.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(MapPaper.base, in: RoundedRectangle(cornerRadius: PlayStyle.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: PlayStyle.cardRadius).strokeBorder(PlayStyle.gold, lineWidth: 3))
            .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityHint(hint)
    }
}

// MARK: - 照準

struct Crosshair: View {
    var active: Bool
    /// 見つめる・近づくの途中なら、外側の輪がたまっていく
    var sensing: ARController.Sensing? = nil

    var body: some View {
        ZStack {
            Circle()
                .stroke(active ? PlayStyle.gold : .white, lineWidth: 2.5)
                .frame(width: 30, height: 30)
            if let sensing {
                Circle()
                    .stroke(.black.opacity(0.35), lineWidth: 5)
                    .frame(width: 52, height: 52)
                Circle()
                    .trim(from: 0, to: sensing.progress)
                    .stroke(sensing.progress >= 1 ? PlayStyle.green : PlayStyle.gold,
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 52, height: 52)
                    .animation(.linear(duration: 0.2), value: sensing.progress)
                Text(label(sensing))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(.black.opacity(0.6), in: Capsule())
                    .fixedSize()
                    .offset(y: 50)
            }
        }
        .shadow(radius: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(sensing == nil)
        .accessibilityLabel(sensing.map(label) ?? "")
    }

    private func label(_ s: ARController.Sensing) -> String {
        switch s.kind {
        case .look: s.progress >= 1 ? "見つめた！" : "じっと見つめて…"
        case .approach: s.progress >= 1 ? "近づいた！" : "もっと近づいて…"
        }
    }
}

// MARK: - 虫眼鏡（画面8）

struct Magnifier: View {
    var text: String
    var body: some View {
        ZStack {
            Circle().fill(.black.opacity(0.55))
            Text(text)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(18)
        }
        .frame(width: 150, height: 150)
        .overlay(Circle().stroke(.white, lineWidth: 4))
        .shadow(radius: 8)
        .overlay(alignment: .trailing) { Text("🤏").font(.title).offset(x: 36) }
        .allowsHitTesting(false)
        .transition(.scale.combined(with: .opacity))
    }
}

// MARK: - 正解の表示（画面5）

struct CorrectOverlay: View {
    var vm: PlayViewModel
    var questionID: String

    var body: some View {
        let q = vm.course.question(questionID)
        let letters = Answers.letters(of: q?.answers.first ?? "")
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("正解！")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(PlayStyle.green)
                if let gem = vm.gems.first(where: { $0.id == questionID })?.gem {
                    VStack(spacing: 2) {
                        GemView(gem: gem, size: 88)
                        Text("\(gem.name)をゲット！").font(.headline)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let stars = vm.engine.stars(for: questionID, in: vm.state) { StarRow(count: stars, size: 26) }
                HStack(spacing: 6) {
                    ForEach(Array(letters.enumerated()), id: \.offset) { _, ch in
                        Text(String(ch))
                            .font(.system(size: 24, weight: .bold))
                            .frame(minWidth: 34, minHeight: 40)
                    }
                }
                if vm.isUsedInJoin(questionID) {
                    Text(vm.course.turn(containing: questionID)?.questions.allSatisfy { vm.state.isSolved($0.id) } == true
                         ? "全部そろった！ 問題用紙をうめよう" : "この答えを、問題用紙に書いておこう")
                        .multilineTextAlignment(.center)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                if let turn = vm.course.turn(containing: questionID) {
                    let n = turn.questions.filter { vm.state.isSolved($0.id) }.count
                    Text("\(turn.title)　\(n)/\(turn.questions.count) 解けた")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(PlayStyle.blue)
                }
                if let turn = vm.currentPaper, turn.questions.contains(where: { $0.id == questionID }) {
                    Button("📄 問題用紙に書く") {
                        vm.closeCorrect()
                        vm.open(.question(turn.id))
                    }
                    .buttonStyle(PrimaryButtonStyle(color: PlayStyle.gold, textColor: .black))
                }
                Button("続ける") { vm.closeCorrect() }
                    .buttonStyle(PrimaryButtonStyle())
            }
            .padding(22)
            .foregroundStyle(.black)
            .background(.white, in: RoundedRectangle(cornerRadius: PlayStyle.cardRadius))
            .padding(.horizontal, 22)
        }
    }
}

// MARK: - 位置合わせ（画面2）

struct AlignOverlay: View {
    var vm: PlayViewModel
    var onClose: () -> Void
    @State private var bigPhoto = false

    var body: some View {
        VStack(spacing: 12) {
            if vm.phase == .alignFailed {
                Spacer()
                VStack(spacing: 14) {
                    Text("保存したときと同じ場所から、明るい状態で映してね")
                        .font(PlayStyle.body.bold())
                        .multilineTextAlignment(.center)
                    Button("もう一度") { vm.startAlign(useMap: true) }
                        .buttonStyle(PrimaryButtonStyle())
                    if vm.snapshot != nil {
                        Button("写真を見る") { bigPhoto = true }
                            .buttonStyle(TextButtonStyle())
                    }
                    Button("やめる", action: onClose).buttonStyle(TextButtonStyle(color: .secondary))
                }
                .padding(20)
                .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: PlayStyle.cardRadius))
                .padding(22)
                Spacer()
            } else {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(message)
                            .font(PlayStyle.body.bold())
                            .foregroundStyle(.white)
                        ProgressView(value: vm.alignProgress)
                            .tint(PlayStyle.green)
                            .scaleEffect(x: 1, y: 2)
                    }
                    if let photo = vm.snapshot {
                        Image(uiImage: photo)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 72, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .onTapGesture { bigPhoto = true }
                    }
                }
                .padding(14)
                .background(PlayStyle.barBackground, in: RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 24)
                Spacer()
                Badge(text: "位置合わせ \(Int(vm.alignProgress * 100))%")
                    .padding(.bottom, 24)
            }
        }
        .padding(.top, 8)
        .overlay {
            if bigPhoto, let photo = vm.snapshot {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFit()
                    .opacity(0.6)
                    .ignoresSafeArea()
                    .onTapGesture { bigPhoto = false }
            }
        }
    }

    private var message: String {
        if !vm.isTrial, vm.ar.tracking == .unavailable, vm.alignSeconds > 3, !vm.ar.isSupported { return "この iPhone では遊べません" }
        if vm.alignProgress >= 1 { return "見つかった！" }
        return vm.alignSeconds < 2 ? "部屋をゆっくり映してね" : "位置を合わせています…"
    }
}

// MARK: - 試しモード（AR なしでボタンからできごとを送る）

struct TrialBoardView: View {
    var vm: PlayViewModel

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1B2A3A), Color(hex: 0x0D1620)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            ScrollView {
                VStack(spacing: 10) {
                    Text("試しモード（AR なし）")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(PlayStyle.gold)
                    Button("📳 振る") { vm.trialShake() }
                        .buttonStyle(.borderedProminent)
                    .tint(PlayStyle.blue)
                    ForEach(vm.course.places, id: \.id) { place in
                        placeCard(place)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 50)
                .padding(.bottom, 200)
            }
        }
    }

    private func placeCard(_ place: Place) -> some View {
        let questions = vm.engine.availableQuestions(in: vm.state).filter { $0.place == place.id }
        let visible = vm.state.visible.filter { $0.action.placeID == place.id }
        let hidden = place.view != nil && vm.trialPeeking != place.id
        let guides = vm.engine.guides(in: vm.state).filter { $0.place == place.id }
        let props = vm.engine.props(in: vm.state).filter { $0.place == place.id }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("📍 \(place.label)").font(.system(size: 15, weight: .bold))
                if place.view != nil { Text(hidden ? "（覗かないと見えない）" : "（覗いている）").font(.caption) }
                Spacer()
                if vm.trialLookingAt == place.id { Text("👁").font(.caption) }
            }
            if !hidden {
                ForEach(guides, id: \.gimmick) { g in
                    Text("📜 \(g.text)").font(.system(size: 14, weight: .bold)).foregroundStyle(Color(hex: 0xF3E2B8))
                }
                ForEach(props) { p in
                    HStack {
                        Text(p.emoji).font(.system(size: 34))
                        Text(p.name).font(.system(size: 14, weight: .bold))
                        if let item = p.item { Text(vm.course.item(item)?.icon ?? "📦").font(.system(size: 24)) }
                    }
                }
                ForEach(questions, id: \.id) { q in
                    Label(q.title, systemImage: vm.state.isSolved(q.id) ? "checkmark.seal.fill" : "questionmark.square.fill")
                        .foregroundStyle(vm.state.isSolved(q.id) ? .gray : PlayStyle.glow)
                        .font(.system(size: 14))
                }
                ForEach(visible.indices, id: \.self) { i in
                    Text(describe(visible[i]))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(PlayStyle.glow)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    if vm.heldItem != nil, !vm.holdsMegaphone {
                        chip("🗝️ ここに使う") { vm.use(on: place.id) }
                    }
                    chip("👆 タップ") { vm.trialTap(place.id) }
                    chip("👁 見る") { vm.trialLook(place.id) }
                    chip("🤏 広げる") { vm.trialPinch(place.id) }
                    chip("✋ こする") { vm.trialRub(place.id) }
                    if place.view != nil { chip("👀 覗く") { vm.trialPeek(place.id) } }
                    chip("🚶 近づく") { vm.trialApproach(place.id) }
                    if vm.hasCamera {
                        chip(place.align != nil ? "📷 視点から撮る" : "📷 撮る") {
                            vm.trialLookingAt = place.id
                            vm.shutter()
                        }
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(12)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 13, weight: .bold))
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .background(.white.opacity(0.15), in: Capsule())
    }

    private func describe(_ e: VisibleEntry) -> String {
        switch e.action {
        case .show(_, let what):
            switch what {
            case .item(let i): return "\(vm.course.item(i)?.icon ?? "") \(vm.course.item(i)?.name ?? i)"
            case .question(let q): return "🃏 \(vm.course.question(q)?.title ?? q)"
            case .model(let m): return "📦 \(PartCatalog.models.first { $0.value == m }?.label ?? m)"
            }
        case .showText(let t, _, let style, _): return style == .glow ? "✨ \(t)" : "🔤 \(t)"
        case .reveal(let t, _):
            let n = Int(Double(t.count) * (e.progress ?? 1))
            return "🔤 \(t.prefix(n))\(String(repeating: "・", count: t.count - n))"
        case .magnify(let t, _): return vm.trialPinching && vm.trialLookingAt == e.action.placeID ? "🔍 \(t)" : "🔍（小さくて読めない）"
        case .effect(let k, _): return "効果：\(k.rawValue)"
        default: return ""
        }
    }
}

extension Action {
    /// 置き場所に出す結果の置き場所
    var placeID: String? {
        switch self {
        case .show(let p, _), .hide(let p, _), .showText(_, let p, _, _), .reveal(_, let p), .magnify(_, let p), .effect(_, let p): p
        default: nil
        }
    }
}

/// ブラックライトを当てたときの、画面の紫の光。真ん中は見えるまま、ふちから紫に染まって、ゆっくり消える
struct UVFlash: View {
    var trigger: Int
    @State private var level = 0.0

    var body: some View {
        RadialGradient(colors: [Color(red: 0.69, green: 0.38, blue: 1).opacity(0.05),
                                Color(red: 0.55, green: 0.2, blue: 1).opacity(0.35),
                                Color(red: 0.25, green: 0.0, blue: 0.6).opacity(0.75)],
                       center: .center, startRadius: 60, endRadius: 520)
            .blendMode(.screen)
            .opacity(level)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: trigger) {
                Task { @MainActor in
                    // つける瞬間に 2 回ちらついてから、ついたままになり、消える
                    for v in [0.8, 0.3, 1.0, 0.5, 1.0] {
                        level = v
                        try? await Task.sleep(for: .milliseconds(70))
                    }
                    try? await Task.sleep(for: .seconds(0.8))
                    withAnimation(.easeOut(duration: 1.2)) { level = 0 }
                }
            }
    }
}

/// 空中ペンで描いた線（2D）。ペンを持っている間は、指で自由に描ける。
/// 光を結べたら、線を金色に光らせて少し残す。タップで結んだときの線もここに出す
struct PenCanvas: View {
    var vm: PlayViewModel

    var body: some View {
        let color = vm.penSuccess ? PlayStyle.gold : Color(red: 0.6, green: 0.95, blue: 1)
        // 毎フレーム、部屋の中の位置から画面の位置を計算し直す（線が描いた所に留まる）
        TimelineView(.animation(paused: vm.penStrokes.isEmpty)) { _ in
        Canvas { ctx, _ in
            for stroke in vm.penStrokes where !stroke.isEmpty {
                let points = stroke.map { vm.ar.project(world: $0) }
                var path = Path()
                var pen = false
                // カメラの後ろに回った所は描かない（線を切る）
                for p in points {
                    if let p {
                        if pen { path.addLine(to: p) } else { path.move(to: p) }
                        pen = true
                    } else {
                        pen = false
                    }
                }
                if stroke.count == 1, let p = points[0] { path.addEllipse(in: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)) }
                let style = StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
                // にじんだ光 → 白い芯
                ctx.stroke(path, with: .color(color.opacity(0.35)), style: StrokeStyle(lineWidth: 18, lineCap: .round, lineJoin: .round))
                ctx.stroke(path, with: .color(color), style: style)
                ctx.stroke(path, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
        }
        .shadow(color: color.opacity(0.8), radius: 8)
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { v in
                    // 指を置き直したら、新しい線
                    if v.startLocation != lastStart {
                        lastStart = v.startLocation
                        vm.penBegan(at: v.location)
                    } else {
                        vm.penMoved(to: v.location)
                    }
                }
                .onEnded { _ in
                    lastStart = nil
                    vm.penEnded()
                },
            including: vm.penMode ? .all : .none
        )
        .allowsHitTesting(vm.penMode)
        .accessibilityLabel("空中ペンで線を描く所")
    }

    @State private var lastStart: CGPoint?
}
