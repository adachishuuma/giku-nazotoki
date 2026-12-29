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

/// 操作バーの代わりに出す：やめる・シャッター・最後に撮った写真
struct CameraBar: View {
    var vm: PlayViewModel

    var body: some View {
        VStack(spacing: 8) {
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
                if photo.dark { Text("🌙").font(.system(size: 14)).padding(4) }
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

    var body: some View {
        let photo = vm.photos.first { $0.id == photoID }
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
                    .onEnded { _ in base = scale })
                .onTapGesture(count: 2) {
                    withAnimation { scale = scale > 1 ? 1 : 2 }
                    base = scale
                }
            }
            .clipped()
            if let photo {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(formatTime(photo.takenAt)).font(PlayStyle.small)
                        if let t = photo.turn.flatMap({ vm.course.turn($0)?.title }) { Text(t).font(PlayStyle.small) }
                        if photo.dark { Text("🌙 暗いときに撮った").font(PlayStyle.small) }
                        ForEach(vm.photoTags(photo), id: \.self) { tag in
                            Text(tag).font(.system(size: 12, weight: .bold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(PlayStyle.gold, in: Capsule()).foregroundStyle(.black)
                        }
                    }
                    HStack {
                        Button("消す", role: .destructive) { confirmDelete = true }
                            .buttonStyle(.bordered)
                        Spacer()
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
        .confirmationDialog("この写真を 消しますか？（消すと もどせません）", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("消す", role: .destructive) {
                vm.deletePhoto(photoID)
                onClose()
            }
        }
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
