#if DEBUG
import SceneKit
import SwiftUI
import UIKit

/// 開発用：作り方ムービーの撮影で、カメラの代わりに映す「3D の部屋」。
/// シミュレーターでは AR（と RealityKit の表示）が動かないので、SceneKit で部屋（床・壁・机・本棚・ソファ・窓）を描き、
/// 謎のありかの光（遊ぶ画面と同じ金色のきらめき）を置いて、スマホを動かしたようにカメラを動かす。リリース版には入らない
struct DemoRoomView: UIViewRepresentable {
    enum Shot {
        /// 部屋を見回して、かくれた光を見つける
        case look
        /// 机まで歩いて、スマホの位置に置く
        case place
        /// 机の光へ近づく（このあと謎を開く）
        case approach
        /// 部屋をゆっくり見ている（紙を見ている間のうしろ）
        case idle
        /// はじめから遊ぶ：見回したあと、知らせ（NazoMovieCamera）で光の所へ近づく
        case tour
    }

    var shot: Shot
    /// tour で、カメラを光の所へ動かす知らせ（中身は光の番号）
    static var cameraNote: Notification.Name { Notification.Name("NazoMovieCamera") }
    /// tour で、空中ペンで光を結ぶ知らせ
    static var drawNote: Notification.Name { Notification.Name("NazoMovieDraw") }
    /// place で、置いたときに呼ぶ
    var onPlaced: (() -> Void)? = nil

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.antialiasingMode = .multisampling4X
        view.backgroundColor = UIColor(red: 0.93, green: 0.91, blue: 0.87, alpha: 1)
        view.rendersContinuously = true
        let c = context.coordinator
        view.scene = c.scene
        c.build()
        view.pointOfView = c.camera
        c.play(shot, onPlaced: onPlaced)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    final class Coordinator {
        let scene = SCNScene()
        let camera = SCNNode()

        /// 机の上・本棚の横の台・窓のそば・ソファの上の、謎のありか
        static let spots: [SCNVector3] = [SCNVector3(1.15, 0.9, -1.75), SCNVector3(-1.75, 1.36, -1.6),
                                          SCNVector3(0.1, 1.55, -2.9), SCNVector3(-1.3, 0.6, 0.7)]
        static let desk = SCNVector3(1.15, 0.85, -1.75)
        /// はじめから遊ぶ見本の、4 つの謎のありか。部屋の入口から見ると N の形に並ぶ
        /// （本棚の下の段 → 本棚の上 → 机の上 → 壁の額）
        static let nSpots: [SCNVector3] = [SCNVector3(-1.6, 0.68, -2.5), SCNVector3(-1.6, 2.0, -2.8),
                                           SCNVector3(1.6, 0.88, -1.9), SCNVector3(1.9, 1.95, -3.1)]
        /// N の形が全部見える所（部屋の入口）
        static let wideEye = SCNVector3(0.15, 1.35, 1.25)
        static let wideTarget = SCNVector3(0.15, 1.15, -2.6)
        var shot: Shot = .idle
        private var activeSpots: [SCNVector3] { shot == .tour ? Self.nSpots : Self.spots }

        func build() {
            let root = scene.rootNode
            func box(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ color: UIColor, at p: SCNVector3, chamfer: CGFloat = 0.01) {
                let g = SCNBox(width: w, height: h, length: l, chamferRadius: min(chamfer, min(w, h, l) / 2))
                let m = SCNMaterial()
                m.lightingModel = .lambert
                m.diffuse.contents = color
                g.materials = [m]
                let n = SCNNode(geometry: g)
                n.position = p
                root.addChildNode(n)
            }
            let wall = UIColor(red: 0.95, green: 0.93, blue: 0.89, alpha: 1)
            let side = UIColor(red: 0.92, green: 0.90, blue: 0.86, alpha: 1)
            let wood = UIColor(red: 0.62, green: 0.45, blue: 0.30, alpha: 1)
            let dark = UIColor(red: 0.40, green: 0.28, blue: 0.19, alpha: 1)
            // 床・壁・天井
            box(6.4, 0.02, 6.4, UIColor(red: 0.72, green: 0.55, blue: 0.38, alpha: 1), at: SCNVector3(0, -0.01, 0), chamfer: 0)
            box(6.4, 2.6, 0.05, wall, at: SCNVector3(0, 1.3, -3.2), chamfer: 0)
            box(0.05, 2.6, 6.4, side, at: SCNVector3(-3.2, 1.3, 0), chamfer: 0)
            box(0.05, 2.6, 6.4, side, at: SCNVector3(3.2, 1.3, 0), chamfer: 0)
            box(6.4, 0.05, 6.4, wall, at: SCNVector3(0, 3.2, 3.2), chamfer: 0)
            box(6.4, 0.02, 6.4, .white, at: SCNVector3(0, 2.6, 0), chamfer: 0)
            // 窓（奥の壁）と、はば木
            box(1.4, 1.0, 0.02, UIColor(red: 0.62, green: 0.80, blue: 0.95, alpha: 1), at: SCNVector3(0.1, 1.5, -3.17), chamfer: 0)
            box(1.5, 0.06, 0.08, .white, at: SCNVector3(0.1, 0.98, -3.14))
            box(6.4, 0.08, 0.02, .white, at: SCNVector3(0, 0.04, -3.17), chamfer: 0)
            // ラグ
            box(2.2, 0.01, 1.6, UIColor(red: 0.55, green: 0.66, blue: 0.62, alpha: 1), at: SCNVector3(-0.2, 0.005, -0.2), chamfer: 0)
            // 机（右奥）といす
            box(1.3, 0.05, 0.65, wood, at: SCNVector3(1.15, 0.74, -1.75))
            for x: Float in [0.56, 1.74] { for z: Float in [-2.0, -1.5] { box(0.05, 0.72, 0.05, dark, at: SCNVector3(x, 0.36, z)) } }
            box(0.45, 0.05, 0.45, dark, at: SCNVector3(1.15, 0.45, -1.2))
            box(0.45, 0.5, 0.05, dark, at: SCNVector3(1.15, 0.72, -0.98))
            // 机の上の本とランプ
            box(0.25, 0.05, 0.18, UIColor(red: 0.75, green: 0.25, blue: 0.22, alpha: 1), at: SCNVector3(0.75, 0.79, -1.85))
            box(0.04, 0.35, 0.04, .darkGray, at: SCNVector3(1.65, 0.94, -1.95))
            box(0.22, 0.12, 0.22, UIColor(red: 0.98, green: 0.88, blue: 0.55, alpha: 1), at: SCNVector3(1.65, 1.14, -1.95))
            // 本棚（左奥）
            box(0.9, 1.9, 0.35, dark, at: SCNVector3(-1.75, 0.95, -2.9))
            let colors: [UIColor] = [.systemBlue, .systemRed, .systemGreen, .systemOrange, .systemPurple]
            for (i, y) in [Float(0.45), 0.9, 1.35].enumerated() {
                box(0.82, 0.03, 0.3, wood, at: SCNVector3(-1.75, y, -2.7))
                for j in 0..<5 {
                    box(0.1, 0.3, 0.22, colors[(i + j) % 5], at: SCNVector3(-2.05 + Float(j) * 0.14, y + 0.17, -2.72))
                }
            }
            // 本棚の横の台
            box(0.5, 1.25, 0.4, wood, at: SCNVector3(-1.75, 0.62, -1.6))
            // ソファ（手前左）
            box(1.6, 0.4, 0.8, UIColor(red: 0.30, green: 0.42, blue: 0.62, alpha: 1), at: SCNVector3(-1.6, 0.2, 0.8), chamfer: 0.06)
            box(1.6, 0.55, 0.2, UIColor(red: 0.26, green: 0.37, blue: 0.56, alpha: 1), at: SCNVector3(-1.6, 0.55, 1.15), chamfer: 0.06)
            // 壁の額（右奥）
            box(0.5, 0.4, 0.03, UIColor(red: 0.45, green: 0.32, blue: 0.22, alpha: 1), at: SCNVector3(1.9, 1.95, -3.16))
            box(0.42, 0.32, 0.02, UIColor(red: 0.95, green: 0.93, blue: 0.85, alpha: 1), at: SCNVector3(1.9, 1.95, -3.14))
            // 植木
            box(0.3, 0.35, 0.3, UIColor(red: 0.85, green: 0.55, blue: 0.35, alpha: 1), at: SCNVector3(2.6, 0.17, -2.7))
            let leaves = SCNNode(geometry: SCNSphere(radius: 0.32))
            leaves.geometry?.firstMaterial?.diffuse.contents = UIColor(red: 0.25, green: 0.55, blue: 0.3, alpha: 1)
            leaves.position = SCNVector3(2.6, 0.7, -2.7)
            root.addChildNode(leaves)

            // あかり
            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.intensity = 420
            root.addChildNode(ambient)
            let sun = SCNNode()
            sun.light = SCNLight()
            sun.light?.type = .directional
            sun.light?.intensity = 650
            sun.light?.castsShadow = true
            sun.light?.shadowRadius = 6
            sun.light?.shadowColor = UIColor(white: 0, alpha: 0.35)
            sun.position = SCNVector3(1.5, 3, 2)
            sun.look(at: SCNVector3(0, 0, -1))
            root.addChildNode(sun)
            let lamp = SCNNode()
            lamp.light = SCNLight()
            lamp.light?.type = .omni
            lamp.light?.intensity = 160
            lamp.light?.color = UIColor.white
            lamp.position = SCNVector3(0, 2.3, -0.5)
            root.addChildNode(lamp)

            // カメラ（スマホ）
            camera.camera = SCNCamera()
            camera.camera?.fieldOfView = 58
            camera.camera?.projectionDirection = .horizontal
            camera.camera?.zNear = 0.05
            camera.position = SCNVector3(0, 1.45, 2.2)
            camera.look(at: SCNVector3(0, 1.0, -2))
            root.addChildNode(camera)
        }

        /// 謎のありかの光（遊ぶ画面と同じ、金色のきらめき。いつもカメラの方を向く）
        func addLight(at p: SCNVector3, pop: Bool = false) {
            let plane = SCNPlane(width: 0.2, height: 0.2)
            let m = SCNMaterial()
            m.lightingModel = .constant
            m.diffuse.contents = Self.glowImage
            m.isDoubleSided = true
            m.writesToDepthBuffer = false
            m.blendMode = .alpha
            plane.materials = [m]
            let n = SCNNode(geometry: plane)
            n.position = p
            n.constraints = [SCNBillboardConstraint()]
            let twinkle = SCNAction.sequence([.scale(to: 0.62, duration: 1.1), .scale(to: 1, duration: 1.1)])
            twinkle.timingMode = .easeInEaseOut
            if pop {
                n.scale = SCNVector3(0.01, 0.01, 0.01)
                n.runAction(.sequence([.scale(to: 1.3, duration: 0.3), .scale(to: 1, duration: 0.2), .repeatForever(twinkle)]))
            } else {
                n.runAction(.repeatForever(twinkle))
            }
            scene.rootNode.addChildNode(n)
        }

        /// 置いたときの、スマホの形の影（カメラと同じ向きで出して、ゆっくり消える）
        func addPhone(like cam: SCNNode) {
            let g = SCNBox(width: 0.075, height: 0.155, length: 0.009, chamferRadius: 0.008)
            let m = SCNMaterial()
            m.lightingModel = .constant
            m.diffuse.contents = UIColor(red: 0.2, green: 0.45, blue: 0.95, alpha: 1)
            m.transparency = 0.55
            g.materials = [m]
            let n = SCNNode(geometry: g)
            n.position = cam.position
            n.orientation = cam.orientation
            n.runAction(.sequence([.wait(duration: 1.6), .fadeOut(duration: 0.9), .removeFromParentNode()]))
            scene.rootNode.addChildNode(n)
        }

        private var observer: NSObjectProtocol?

        /// 光の所（番号）へ近づく。-1 なら天井を見上げて、大謎の光を出す
        func listen() {
            observer = NotificationCenter.default.addObserver(forName: DemoRoomView.cameraNote, object: nil, queue: .main) { [weak self] n in
                let i = n.object as? Int ?? 0
                MainActor.assumeIsolated { self?.visit(i) }
            }
            drawObserver = NotificationCenter.default.addObserver(forName: DemoRoomView.drawNote, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.drawN() }
            }
        }
        private var drawObserver: NSObjectProtocol?

        /// 空中ペンで、光を順に結ぶ（入口まで下がって、ペン先が光から光へ動き、金色の線が残る）
        func drawN() {
            go(from: Self.wideEye, to: Self.wideTarget, duration: 1.8)
            // 光が全部入るよう、見える広さを広げる
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 1.8
            camera.camera?.fieldOfView = 68
            SCNTransaction.commit()
            let pts = Self.nSpots
            let tip = SCNNode(geometry: SCNSphere(radius: 0.06))
            let tm = SCNMaterial()
            tm.lightingModel = .constant
            tm.diffuse.contents = UIColor.white
            tm.readsFromDepthBuffer = false
            tip.geometry?.materials = [tm]
            tip.renderingOrder = 20
            tip.position = pts[0]
            tip.opacity = 0
            scene.rootNode.addChildNode(tip)
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2.0))
                tip.runAction(.fadeIn(duration: 0.2), completionHandler: nil)
                for i in 1..<pts.count {
                    let seg = 1.1
                    addLine(from: pts[i - 1], to: pts[i], duration: seg)
                    tip.runAction(.move(to: pts[i], duration: seg), completionHandler: nil)
                    try? await Task.sleep(for: .seconds(seg + 0.15))
                }
                tip.runAction(.sequence([.wait(duration: 0.4), .fadeOut(duration: 0.3), .removeFromParentNode()]), completionHandler: nil)
            }
        }

        /// 光る線を、始まりから終わりへ伸ばす
        func addLine(from a: SCNVector3, to b: SCNVector3, duration: Double) {
            let d = simd_float3(b.x - a.x, b.y - a.y, b.z - a.z)
            let len = CGFloat(simd_length(d))
            let g = SCNCylinder(radius: 0.04, height: len)
            let m = SCNMaterial()
            m.lightingModel = .constant
            m.diffuse.contents = UIColor(red: 1, green: 0.78, blue: 0.2, alpha: 1)
            m.readsFromDepthBuffer = false
            g.materials = [m]
            let n = SCNNode(geometry: g)
            n.renderingOrder = 10
            // 根元を始まりの点に置き、線の向きへ回す
            n.pivot = SCNMatrix4MakeTranslation(0, -Float(len) / 2, 0)
            n.simdPosition = simd_float3(a.x, a.y, a.z)
            n.simdOrientation = simd_quatf(from: simd_float3(0, 1, 0), to: simd_normalize(d))
            n.scale = SCNVector3(1, 0.001, 1)
            scene.rootNode.addChildNode(n)
            n.runAction(.customAction(duration: duration) { node, t in
                node.scale = SCNVector3(1, max(0.001, Float(t) / Float(duration)), 1)
            })
        }

        func visit(_ i: Int) {
            if i < 0 {
                let top = SCNVector3(0.3, 2.5, -1.0)
                addLight(at: top, pop: true)
                go(from: SCNVector3(0.2, 1.4, 0.6), to: top, duration: 2.2)
                return
            }
            let p = activeSpots[i % activeSpots.count]
            // 部屋のまん中の方から、光を少し上から見る
            let c = SCNVector3(0, 1.4, 0.4)
            var d = SCNVector3(c.x - p.x, 0, c.z - p.z)
            let len = max(0.01, sqrt(d.x * d.x + d.z * d.z))
            d = SCNVector3(d.x / len, 0, d.z / len)
            go(from: SCNVector3(p.x + d.x * 0.95, p.y + 0.35, p.z + d.z * 0.95), to: p, duration: 2.2)
        }

        /// 光の絵：外へ向かって消えるにじみと、白い芯と、十字のきらめき
        static let glowImage: UIImage = {
            let size = CGSize(width: 128, height: 128)
            return UIGraphicsImageRenderer(size: size).image { ctx in
                let c = ctx.cgContext
                let gold = UIColor(red: 0.96, green: 0.66, blue: 0, alpha: 1)
                let colors = [UIColor.white.cgColor, gold.cgColor, gold.withAlphaComponent(0).cgColor] as CFArray
                if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.25, 1]) {
                    c.drawRadialGradient(g, startCenter: CGPoint(x: 64, y: 64), startRadius: 0, endCenter: CGPoint(x: 64, y: 64), endRadius: 64, options: [])
                }
                c.setFillColor(UIColor.white.withAlphaComponent(0.9).cgColor)
                c.fill(CGRect(x: 62, y: 8, width: 4, height: 112))
                c.fill(CGRect(x: 8, y: 62, width: 112, height: 4))
            }
        }()

        /// カメラを、目の位置 from から target を見る形へ動かす
        func go(from: SCNVector3, to target: SCNVector3, duration: Double) {
            SCNTransaction.begin()
            SCNTransaction.animationDuration = duration
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            camera.position = from
            camera.look(at: target)
            SCNTransaction.commit()
        }

        func play(_ shot: Shot, onPlaced: (() -> Void)?) {
            self.shot = shot
            if shot != .place { activeSpots.forEach { addLight(at: $0) } }
            Task { @MainActor in
                switch shot {
                case .look:
                    try? await Task.sleep(for: .seconds(0.6))
                    go(from: SCNVector3(0.2, 1.45, 1.8), to: SCNVector3(-1.8, 1.1, -2.2), duration: 2.6)
                    try? await Task.sleep(for: .seconds(2.8))
                    go(from: SCNVector3(0.3, 1.45, 1.4), to: SCNVector3(0.1, 1.4, -3), duration: 2.2)
                    try? await Task.sleep(for: .seconds(2.4))
                    go(from: SCNVector3(0.5, 1.35, 0.3), to: Self.desk, duration: 2.6)
                case .place:
                    try? await Task.sleep(for: .seconds(0.8))
                    // スマホを持って、机の上まで歩いていく
                    let hand = SCNVector3(1.13, 1.0, -1.5)
                    go(from: SCNVector3(0.9, 1.3, 0.2), to: Self.desk, duration: 1.6)
                    try? await Task.sleep(for: .seconds(1.8))
                    go(from: hand, to: SCNVector3(1.16, 0.8, -1.95), duration: 2.4)
                    try? await Task.sleep(for: .seconds(2.8))
                    // 「ここに置く」：スマホのあった所に置く
                    onPlaced?()
                    addPhone(like: camera)
                    // 少し下がって、スマホのあった所に謎が残っているのを見る
                    go(from: SCNVector3(0.75, 1.4, -0.35), to: hand, duration: 2.2)
                    try? await Task.sleep(for: .seconds(0.5))
                    addLight(at: hand, pop: true)
                case .approach:
                    try? await Task.sleep(for: .seconds(0.4))
                    go(from: SCNVector3(0.95, 1.2, -0.9), to: Self.desk, duration: 2.6)
                case .idle:
                    go(from: SCNVector3(0.3, 1.45, 1.2), to: SCNVector3(0.4, 1.0, -2.2), duration: 6)
                case .tour:
                    listen()
                    try? await Task.sleep(for: .seconds(0.5))
                    go(from: SCNVector3(0.2, 1.45, 1.8), to: SCNVector3(-1.8, 1.1, -2.2), duration: 2.2)
                    try? await Task.sleep(for: .seconds(2.3))
                    go(from: SCNVector3(0.3, 1.45, 1.6), to: SCNVector3(1.6, 1.0, -2.0), duration: 2.2)
                }
            }
        }
    }
}
#endif
