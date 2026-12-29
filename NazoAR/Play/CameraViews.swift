import NazoCore
import SwiftUI

// カメラの画面（play-screens.md 画面17〜20）。判定は NazoCore、ここは見せるだけ。

// MARK: - 画面17 カメラモード

/// 写る範囲の枠（画面の中央 90% の四隅に、薄い角かっこ）
struct CameraFrame: View {
    var body: some View {
        GeometryReader { geo in
            let m = (1 - PhotoMath.frameMargin) / 2
            let rect = CGRect(x: geo.size.width * m, y: geo.size.height * m,
                              width: geo.size.width * PhotoMath.frameMargin, height: geo.size.height * PhotoMath.frameMargin)
            Path { p in
                let l: CGFloat = 28
                for (x, y, dx, dy) in [(rect.minX, rect.minY, l, l), (rect.maxX, rect.minY, -l, l),
                                       (rect.minX, rect.maxY, l, -l), (rect.maxX, rect.maxY, -l, -l)] {
                    p.move(to: CGPoint(x: x + dx, y: y))
                    p.addLine(to: CGPoint(x: x, y: y))
                    p.addLine(to: CGPoint(x: x, y: y + dy))
                }
            }
            .stroke(.white.opacity(0.6), lineWidth: 2)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// シャッターを押した瞬間の白い光
struct ShutterFlash: View {
    var trigger: Int
    @State private var level = 0.0

    var body: some View {
        Color.white
            .opacity(level)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .onChange(of: trigger) {
                level = 0.85
                withAnimation(.easeOut(duration: 0.35)) { level = 0 }
            }
    }
}

/// 2 本指でアップ・もどす
struct ZoomPinchLayer: View {
    var vm: PlayViewModel
    @State private var base: CGFloat?

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .ignoresSafeArea()
            .gesture(MagnifyGesture()
                .onChanged { v in
                    if base == nil { base = vm.zoom }
                    vm.setZoom((base ?? 1) * v.magnification)
                }
                .onEnded { _ in base = nil })
    }
}

/// アップの倍率を選ぶボタン（1× 2× 4×）。ピンチで決めた倍率も出す
struct ZoomButtons: View {
    var vm: PlayViewModel

    var body: some View {
        HStack(spacing: 8) {
            ForEach([1, 2, 4] as [CGFloat], id: \.self) { z in
                let near = abs(vm.zoom - z) < 0.05
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { vm.setZoom(z) }
                } label: {
                    Text(near ? "\(Int(z))×" : (isCurrentRange(z) ? String(format: "%.1f×", vm.zoom) : "\(Int(z))"))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(near || isCurrentRange(z) ? PlayStyle.gold : .white)
                        .frame(width: 44, height: 44)
                        .background(.black.opacity(0.45), in: Circle())
                }
                .accessibilityLabel("\(Int(z)) 倍")
            }
        }
    }

    /// 今の倍率を、どのボタンの所に出すか（1〜2 未満は 1、2〜4 未満は 2、4 以上は 4）
    private func isCurrentRange(_ z: CGFloat) -> Bool {
        guard [1, 2, 4].allSatisfy({ abs(vm.zoom - $0) >= 0.05 }) else { return false }
        switch z {
        case 1: return vm.zoom < 2
        case 2: return vm.zoom >= 2 && vm.zoom < 4
        default: return vm.zoom >= 4
        }
    }
}

/// 操作バーの代わりに出す：やめる・シャッター・最後に撮った写真
struct CameraBar: View {
    var vm: PlayViewModel

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                if vm.canUseFront {
                    Button {
                        vm.setCameraSide(vm.cameraSide == .back ? .front : .back)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Label(vm.cameraSide == .back ? "内カメにする" : "外カメにもどす", systemImage: "arrow.triangle.2.circlepath.camera")
                            .font(.system(size: 13, weight: .bold))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(.black.opacity(0.5), in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .accessibilityLabel("カメラを切り替える")
                }
                if let left = vm.filmLeft {
                    Text("のこり \(left) 枚")
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.black.opacity(0.5), in: Capsule())
                        .foregroundStyle(left > 0 ? .white : .red)
                }
            }
            if vm.cameraSide == .back { ZoomButtons(vm: vm) }
            if !vm.canShoot && !vm.isTrial {
                Badge(text: "ゆっくり動かしてから 撮ってね")
            }
            HStack {
                Button("やめる") { vm.exitCamera() }
                    .font(.system(size: 16, weight: .bold))
                    .buttonStyle(TextButtonStyle(color: PlayStyle.gold))
                    .frame(width: 80)
                Spacer()
                Button { vm.shutter() } label: {
                    ZStack {
                        Circle().stroke(.white, lineWidth: 4).frame(width: 82, height: 82)
                        Circle().fill(.white).frame(width: 68, height: 68)
                    }
                    .opacity(vm.canShoot ? 1 : 0.4)
                }
                .disabled(!vm.canShoot)
                .accessibilityLabel("シャッター")
                Spacer()
                Button { vm.open(.photos) } label: {
                    Group {
                        if let last = vm.photos.last, let image = vm.photoImage(last.id) {
                            Image(uiImage: image).resizable().scaledToFill()
                        } else {
                            Text(vm.photos.isEmpty ? "" : "🖼️").font(.system(size: 22))
                        }
                    }
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.8), lineWidth: 1.5))
                }
                .frame(width: 80)
                .disabled(vm.photos.isEmpty)
                .accessibilityLabel("写真の一覧")
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 8)
            .background(PlayStyle.barBackground, in: RoundedRectangle(cornerRadius: PlayStyle.barRadius))
        }
    }
}

// MARK: - 画面20 そろった瞬間

struct AlignedOverlay: View {
    var vm: PlayViewModel
    var photoID: String
    @State private var glow = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 16) {
                Group {
                    if let image = vm.photoImage(photoID) {
                        Image(uiImage: image).resizable().scaledToFit()
                    } else {
                        RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.2)).aspectRatio(0.75, contentMode: .fit)
                    }
                }
                .frame(maxWidth: 260, maxHeight: 360)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(PlayStyle.gold, lineWidth: glow ? 5 : 0))
                .shadow(color: PlayStyle.gold.opacity(glow ? 0.9 : 0), radius: glow ? 24 : 0)
                .scaleEffect(glow ? 1 : 0.92)
                Text("そろった！")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(PlayStyle.gold)
                    .shadow(color: .black.opacity(0.5), radius: 4)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { vm.alignedPhoto = nil }
        .onAppear { withAnimation(.spring(duration: 0.4)) { glow = true } }
        .transition(.opacity)
    }
}

// MARK: - 画面18 写真の一覧と拡大表示

struct PhotoGrid: View {
    var vm: PlayViewModel
    /// 合わせる台に置く
    var onPlace: (String) -> Void
    @State private var zoomed: String?

    var body: some View {
        let list = Array(vm.photos.reversed())
        VStack(alignment: .leading, spacing: 10) {
            if list.isEmpty {
                Text("まだ 写真が ない。カメラで 撮ってみよう").foregroundStyle(.secondary)
            } else {
                Text("\(list.count) / \(maxPhotos) 枚").font(PlayStyle.small).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach(list, id: \.id) { photo in
                    PhotoThumb(vm: vm, photo: photo)
                        .onTapGesture { zoomed = photo.id }
                        .draggable("photo:\(photo.id)") { PhotoThumb(vm: vm, photo: photo).frame(width: 70, height: 70) }
                }
            }
        }
        .fullScreenCover(item: Binding(get: { zoomed.map(ZoomID.init) }, set: { zoomed = $0?.id })) { z in
            PhotoZoomView(vm: vm, photoID: z.id, onPlace: { onPlace($0); zoomed = nil }, onClose: { zoomed = nil })
        }
    }

    private struct ZoomID: Identifiable { let id: String }
}

struct PhotoThumb: View {
    var vm: PlayViewModel
    var photo: PhotoRecord

    var body: some View {
        Color(.systemGray5)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image = vm.photoImage(photo.id) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Text("写真が 見つからない").font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .topTrailing) {
                if let tag = vm.photoTags(photo).last {
                    Text(tag)
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(PlayStyle.gold, in: Capsule())
                        .foregroundStyle(.black)
                        .padding(4)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if !(vm.state.captured?[photo.id] ?? []).isEmpty {
                    Text("とじこめた")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(PlayStyle.blue, in: Capsule())
                        .foregroundStyle(.white)
                        .padding(4)
                }
            }
            .accessibilityLabel("写真 \(photo.id)")
    }
}

struct PhotoZoomView: View {
    var vm: PlayViewModel
    var photoID: String
    var onPlace: (String) -> Void
    var onClose: () -> Void
    @State private var scale: CGFloat = 1
    @State private var base: CGFloat = 1
    @State private var confirmDelete = false
    @State private var sentZoomed = false

    var body: some View {
        let photo = vm.photos.first { $0.id == photoID }
        let captured = vm.state.captured?[photoID] ?? []
        VStack(spacing: 12) {
            HStack {
                Spacer()
                SheetCloseButton(action: onClose)
            }
            .padding(.horizontal, 16)
            GeometryReader { geo in
                Group {
                    if let image = vm.photoImage(photoID) {
                        Image(uiImage: image).resizable().scaledToFit()
                    } else {
                        Text("写真が 見つからない").foregroundStyle(.secondary)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .scaleEffect(scale)
                .gesture(MagnifyGesture()
                    .onChanged { scale = min(4, max(1, base * $0.magnification)) }
                    .onEnded { _ in base = scale; sendZoomIfNeeded() })
                .onTapGesture(count: 2) {
                    withAnimation { scale = scale > 1 ? 1 : 2 }
                    base = scale
                    sendZoomIfNeeded()
                }
            }
            .clipped()
            if let photo {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(formatTime(photo.takenAt)).font(PlayStyle.small)
                        if let t = photo.turn.flatMap({ vm.course.turn($0)?.title }) { Text(t).font(PlayStyle.small) }
                        ForEach(vm.photoTags(photo), id: \.self) { tag in
                            Text(tag).font(.system(size: 12, weight: .bold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(PlayStyle.gold, in: Capsule()).foregroundStyle(.black)
                        }
                    }
                    if !captured.isEmpty {
                        Text("この写真に とじこめている：\(captured.compactMap { vm.course.thing($0)?.label }.joined(separator: "・"))")
                            .font(PlayStyle.small)
                            .foregroundStyle(PlayStyle.blue)
                    }
                    HStack {
                        Button("消す", role: .destructive) { confirmDelete = true }
                            .buttonStyle(.bordered)
                        Spacer()
                        Button("部屋の物に使う") {
                            onClose()
                            vm.holdPhoto(photoID)
                        }
                        .buttonStyle(.bordered)
                        Button("合わせる台に置く") { onPlace(photoID) }
                            .buttonStyle(.borderedProminent)
                            .tint(PlayStyle.blue)
                    }
                    .controlSize(.large)
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 12)
        .background(Color(.systemBackground))
        .onAppear { vm.openPhoto(photoID, zoomed: false) }
        .confirmationDialog("この写真を 消しますか？（消すと もどせません）", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("消す", role: .destructive) {
                vm.deletePhoto(photoID)
                onClose()
            }
        }
    }
}

extension PhotoZoomView {
    /// 1.5 倍より大きく見たら、アップで見たことを 1 回だけ知らせる
    fileprivate func sendZoomIfNeeded() {
        guard scale > 1.5, !sentZoomed else { return }
        sentZoomed = true
        vm.openPhoto(photoID, zoomed: true)
    }
}

/// 写真だけのシート（カメラモードの小さな絵から開く）
struct PhotosSheet: View {
    var vm: PlayViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("🖼️ 写真").font(PlayStyle.title)
                    Spacer()
                    SheetCloseButton { vm.sheet = nil }
                }
                PhotoGrid(vm: vm) { id in
                    vm.pendingTablePhoto = id
                    vm.open(.inventory)
                }
            }
            .padding(20)
        }
    }
}

// MARK: - 画面21 閉じ込めた・放した

struct CaptureOverlay: View {
    var vm: PlayViewModel
    var show: PlayViewModel.CaptureShow
    @State private var appear = false

    var body: some View {
        let thing = vm.course.thing(show.thing)
        let art = thing.flatMap { t in
            ThingArt.composed(look: t.look, behavior: t.behavior, loader: vm.courseImage, mirrored: false, includeExtras: false)?.image
        }
        VStack(spacing: 14) {
            Group {
                if let art {
                    Image(uiImage: art).resizable().scaledToFit()
                } else {
                    Text("✨").font(.system(size: 60))
                }
            }
            .frame(width: 120, height: 120)
            .scaleEffect(appear ? 1 : (show.released ? 0.3 : 1.4))
            .opacity(appear ? 1 : 0)
            Text(show.released ? "\(thing?.label ?? "")を 部屋に はなした" : "\(thing?.label ?? "")を 写真に とじこめた")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
        }
        .padding(28)
        .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 24))
        .allowsHitTesting(false)
        .onAppear { withAnimation(.spring(duration: 0.5)) { appear = true } }
    }
}
