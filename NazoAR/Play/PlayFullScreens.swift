import AVFoundation
import NazoCore
import SwiftUI

// MARK: - スタート（画面1）

struct StartView: View {
    var vm: PlayViewModel
    var onClose: () -> Void
    @State private var askResume = false
    @State private var confirmFresh = false
    @State private var cameraDenied = false

    var body: some View {
        let c = vm.course
        VStack(spacing: 16) {
            HStack {
                Button("閉じる", action: onClose).frame(minHeight: PlayStyle.minTap)
                Spacer()
            }
            Text(c.title).font(PlayStyle.title).foregroundStyle(PlayStyle.blue)
            Group {
                if let photo = vm.snapshot {
                    Image(uiImage: photo).resizable().scaledToFill()
                } else {
                    ZStack {
                        Color(.secondarySystemBackground)
                        Text("🏠🔍").font(.system(size: 44))
                    }
                }
            }
            .frame(height: 120)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            ScrollView {
                Text(c.story).font(PlayStyle.body).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                number("\(c.turns.count)", "ターン")
                number(c.timeLimitSec.map { "\($0 / 60)分" } ?? "なし", "制限時間")
                number("\(c.turns.reduce(0) { $0 + $1.questions.count } + 1)", "謎の数")
            }
            Spacer()
            Text("部屋の電気をつけてから始めてね")
                .font(PlayStyle.small)
                .foregroundStyle(.secondary)
            Button("スタート") { tapStart() }
                .buttonStyle(PrimaryButtonStyle())
        }
        .padding(20)
        .background(Color(.systemBackground))
        .confirmationDialog("続きから遊びますか？", isPresented: $askResume, titleVisibility: .visible) {
            Button("続きから") { vm.begin(resume: true) }
            Button("最初から") { confirmFresh = true }
            Button("やめる", role: .cancel) {}
        }
        .confirmationDialog("最初からにすると、今までの記録は消えます", isPresented: $confirmFresh, titleVisibility: .visible) {
            Button("最初から", role: .destructive) { vm.begin(resume: false) }
            Button("やめる", role: .cancel) {}
        }
        .fullScreenCover(isPresented: $cameraDenied) {
            CameraDeniedView { cameraDenied = false }
        }
    }

    private func number(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 18, weight: .bold)).foregroundStyle(PlayStyle.blue)
            Text(label).font(PlayStyle.small).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func tapStart() {
        Task { @MainActor in
            guard await Self.cameraAllowed(needed: !vm.isTrial) else {
                cameraDenied = true
                return
            }
            if vm.hasSave { askResume = true } else { vm.begin(resume: false) }
        }
    }

    static func cameraAllowed(needed: Bool) async -> Bool {
        guard needed else { return true }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        default: return false
        }
    }
}

struct CameraDeniedView: View {
    var onClose: () -> Void
    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Text("📷").font(.system(size: 60))
            Text("部屋を映して謎を探すために、カメラを使います")
                .font(PlayStyle.body.bold())
                .multilineTextAlignment(.center)
            Button("設定を開く") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            .buttonStyle(PrimaryButtonStyle())
            Button("戻る", action: onClose).frame(minHeight: PlayStyle.minTap)
            Spacer()
        }
        .padding(24)
    }
}

// MARK: - クリア（画面15）

struct ClearView: View {
    var vm: PlayViewModel
    var onClose: () -> Void
    @State private var confirmRetry = false

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("🎉").font(.system(size: 60))
            Text("脱出成功！").font(.system(size: 28, weight: .bold)).foregroundStyle(PlayStyle.green)
            ResultCard(vm: vm)
            if !hiddenFlags.isEmpty {
                let found = hiddenFlags.filter { vm.state.flag($0) }.count
                Text("⭐ 隠し要素　\(found)/\(hiddenFlags.count) 見つけた")
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(PlayStyle.gold.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
            }
            Spacer()
            ShareLink(item: shareImage, preview: SharePreview("脱出成功！", image: shareImage)) {
                Text("結果を共有").frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle())
            Button("もう一度遊ぶ") { confirmRetry = true }
                .frame(minHeight: PlayStyle.minTap)
            Button("閉じる", action: onClose).frame(minHeight: PlayStyle.minTap)
        }
        .padding(24)
        .background(Color(.systemBackground))
        .confirmationDialog("最初から遊びますか？", isPresented: $confirmRetry, titleVisibility: .visible) {
            Button("もう一度遊ぶ") { vm.restart() }
            Button("やめる", role: .cancel) {}
        }
    }

    /// ★未決：隠し要素の決め方。仮に「hidden_ で始まる旗が立った数」
    private var hiddenFlags: [String] { vm.course.flags.filter { $0.hasPrefix("hidden_") } }

    private var shareImage: Image {
        let renderer = ImageRenderer(content: ResultCard(vm: vm, forShare: true).frame(width: 360).padding().background(.white))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) } ?? Image(systemName: "star")
    }
}

struct ResultCard: View {
    var vm: PlayViewModel
    var forShare = false

    var body: some View {
        VStack(spacing: 10) {
            if forShare {
                Text("\(vm.course.title)　脱出成功！").font(.headline)
            }
            HStack {
                stat(formatTime(vm.save.elapsed) + (vm.save.timeUp ? "（時間切れ）" : ""), "タイム")
                stat("\(vm.state.hintsUsed)", "ヒント")
                stat("\(vm.state.mistakes)", "ミス")
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 22, weight: .bold)).foregroundStyle(PlayStyle.blue).minimumScaleFactor(0.5)
            Text(label).font(PlayStyle.small).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 時間切れ（画面16）

struct TimeUpView: View {
    var vm: PlayViewModel
    var onClose: () -> Void
    @State private var showAnswers = false

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("時間切れ！").font(.system(size: 30, weight: .bold)).foregroundStyle(PlayStyle.red)
            ResultCard(vm: vm)
            if showAnswers {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(unsolved, id: \.id) { q in
                        Text("\(q.title)：\(q.answers.first ?? "")")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            }
            Spacer()
            Button("続けて遊ぶ") { vm.continueAfterTimeUp() }.buttonStyle(PrimaryButtonStyle())
            Button("答えを見る") {
                showAnswers = true
                vm.showAnswer()
            }
            .frame(minHeight: PlayStyle.minTap)
            Button("閉じる", action: onClose).frame(minHeight: PlayStyle.minTap)
        }
        .padding(24)
        .background(Color(.systemBackground))
    }

    private var unsolved: [Question] {
        guard let turn = vm.currentTurn else { return [vm.course.finale.asQuestion] }
        return turn.questions.filter { !vm.state.isSolved($0.id) }
            + [vm.displayQuestion(turn.id)].compactMap { $0 }
    }
}
