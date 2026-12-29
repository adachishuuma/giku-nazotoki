@preconcurrency import AVFoundation
import NazoCore
import Observation
import os
import SwiftUI
import UIKit
import Vision

/// 内カメ（作り方 A。ar.md）。内カメにしている間は AR を止めて内カメの映像を映し、外カメに戻すと AR を再開する。
/// 撮った画像は左右反転しない（カメラから見たまま）。物は ThingArt で描き足す。
@MainActor
@Observable
final class FrontCamera: NSObject {
    /// 今の内カメのつながり（やり直すたびに作り直すので、画面はこれを見て付け替える）
    private(set) var session = AVCaptureSession()
    @ObservationIgnored private var output = AVCapturePhotoOutput()
    @ObservationIgnored private var continuation: CheckedContinuation<UIImage?, Never>?
    @ObservationIgnored private(set) var running = false
    /// 映像が実際に届いた数（届くまで「映っている」とみなさない）
    @ObservationIgnored private let frames = FrameCounter()
    @ObservationIgnored private let frameQueue = DispatchQueue(label: "front.frames")

    /// 内カメの映像を流し始める（画面に映すため。AR を止めてから呼ぶ）。
    /// AR がカメラを手放すまでは「動いている」と返っても映像が来ないことがあるので、
    /// 映像が届くまで待ち、届かなければ作り直して ★4 回までやり直す
    func start() async -> Bool {
        guard !running else { return true }
        for attempt in 0..<5 {
            try? await Task.sleep(for: .milliseconds(attempt == 0 ? 300 : 400))
            guard let s = makeSession() else { return false }
            frames.reset()
            await Task.detached { s.startRunning() }.value
            // 映像が来るまで最大 ★1.2 秒待つ
            for _ in 0..<12 {
                if frames.count > 0 { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            if frames.count > 0 && s.isRunning {
                running = true
                return true
            }
            print("内カメの映像が来ない（\(attempt + 1) 回目）")
            await Task.detached { s.stopRunning() }.value
        }
        return false
    }

    /// 新しいつながりを作る（前のは捨てる）
    private func makeSession() -> AVCaptureSession? {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: device) else { return nil }
        let s = AVCaptureSession()
        let photo = AVCapturePhotoOutput()
        let video = AVCaptureVideoDataOutput()
        video.alwaysDiscardsLateVideoFrames = true
        video.setSampleBufferDelegate(frames, queue: frameQueue)
        s.beginConfiguration()
        s.sessionPreset = .photo
        guard s.canAddInput(input), s.canAddOutput(photo) else {
            s.commitConfiguration()
            return nil
        }
        s.addInput(input)
        s.addOutput(photo)
        if s.canAddOutput(video) { s.addOutput(video) }
        s.commitConfiguration()
        session = s
        output = photo
        return s
    }

    /// 内カメの映像を止める（このあと AR を再開する）
    func stop() async {
        guard running else { return }
        running = false
        let s = session
        await Task.detached { s.stopRunning() }.value
    }

    /// 流している内カメで 1 枚撮る（失敗したら nil）
    func capture() async -> UIImage? {
        guard running, continuation == nil else { return nil }
        if let c = output.connection(with: .video), c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        return await withCheckedContinuation { cont in
            continuation = cont
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    /// 顔が写っているか（Apple 標準の顔の検出。★仮：1 つでも見つかれば写っている）
    static func hasFace(_ image: UIImage) async -> Bool {
        guard let cg = image.cgImage else { return false }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        return await Task.detached {
            let req = VNDetectFaceRectanglesRequest()
            try? VNImageRequestHandler(cgImage: cg, orientation: orientation).perform([req])
            return !(req.results ?? []).isEmpty
        }.value
    }

    /// 内カメの写真に、写っていた物を描き足す（物の位置を、内カメの向きで画面に写す）
    static func compose(_ photo: UIImage, shot: PhotoShot, things: [(look: ThingLook, behavior: ThingBehavior, size: Double, position: [Double])],
                        loader: ((String) -> UIImage?)?) -> UIImage {
        let size = photo.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            photo.draw(in: CGRect(origin: .zero, size: size))
            guard let lens = FrontLens(shot: shot) else { return }
            // 遠い物から描く
            let sorted = things.map { ($0, lens.depth($0.position)) }.sorted { $0.1 > $1.1 }
            for (t, _) in sorted {
                guard let p = lens.project(t.position, imageSize: size, imageAspect: size.width / size.height) else { continue }
                let mirrored = t.behavior.effectiveMirror == .mirrored
                guard let art = ThingArt.composed(look: t.look, behavior: t.behavior, loader: loader, mirrored: mirrored) else { continue }
                let h = CGFloat(t.size / max(p.depth, 0.1)) * p.pixelsPerMeter / art.boardFraction
                let w = h * art.image.size.width / art.image.size.height
                let rect = CGRect(x: p.point.x - w / 2, y: p.point.y - h * art.boardCenter, width: w, height: h)
                art.image.draw(in: rect)
            }
        }
    }
}

extension FrontCamera: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = photo.fileDataRepresentation()
        Task { @MainActor in
            let image = data.flatMap(UIImage.init(data:)).map(Self.upright)
            self.continuation?.resume(returning: image)
            self.continuation = nil
        }
    }

    /// 向きの情報を画素に焼き込む（描き足す位置をそろえるため）
    static func upright(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: image.size)) }
    }
}

/// 内カメの向き（スマホの向きを上の軸のまわりに 180° 回したもの）で、部屋の点を写真の点にする
private struct FrontLens {
    let pos: SIMD3<Double>
    let right: SIMD3<Double>
    let up: SIMD3<Double>
    let forward: SIMD3<Double>
    let fovDeg: Double

    init?(shot: PhotoShot) {
        guard shot.position.count == 3, shot.orientation.count == 4 else { return nil }
        let q = simd_quatd(ix: shot.orientation[0], iy: shot.orientation[1], iz: shot.orientation[2], r: shot.orientation[3])
        pos = SIMD3(shot.position[0], shot.position[1], shot.position[2])
        // 内カメ：前は +Z、右は -X（スマホから見て）
        forward = q.act(SIMD3(0, 0, 1))
        right = q.act(SIMD3(-1, 0, 0))
        up = q.act(SIMD3(0, 1, 0))
        fovDeg = shot.fovDeg
    }

    func depth(_ p: [Double]) -> Double {
        guard p.count == 3 else { return 0 }
        return simd_dot(SIMD3(p[0], p[1], p[2]) - pos, forward)
    }

    func project(_ p: [Double], imageSize: CGSize, imageAspect: Double) -> (point: CGPoint, depth: Double, pixelsPerMeter: CGFloat)? {
        guard p.count == 3 else { return nil }
        let d = SIMD3(p[0], p[1], p[2]) - pos
        let z = simd_dot(d, forward)
        guard z > 0.05 else { return nil }
        let tanV = tan(fovDeg * .pi / 360)
        let tanH = tanV * imageAspect
        let x = simd_dot(d, right) / z / tanH
        let y = simd_dot(d, up) / z / tanV
        let pt = CGPoint(x: (x + 1) / 2 * imageSize.width, y: (1 - y) / 2 * imageSize.height)
        return (pt, z, CGFloat(imageSize.height / 2 / tanV))
    }
}

extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

/// 内カメの映像を画面いっぱいに映す（鏡のように左右反転して見せる）
struct FrontCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.backgroundColor = .black
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        // やり直しで作り直したつながりに付け替える
        if uiView.previewLayer.session !== session { uiView.previewLayer.session = session }
    }
}

/// 内カメの映像が届いた数を数える（別のスレッドから呼ばれる）
final class FrameCounter: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: 0)
    var count: Int { lock.withLock { $0 } }
    func reset() { lock.withLock { $0 = 0 } }
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        lock.withLock { $0 += 1 }
    }
}
