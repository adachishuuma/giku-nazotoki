import ARKit
import CoreMotion
import NazoCore
import Observation
import RealityKit
import Combine
import UIKit

/// AR の担当（ar.md）。置く・覚える・見え方・できごとを作る・結果を AR に出す。
/// 判定のロジックは持たない。できごとを作って onEvent に渡し、遊ぶ画面から頼まれた物を出すだけ。
/// AR の状態はメインスレッドで扱う（セッションの通知は使わず、メインスレッドで 1 秒に 10 回、今の様子を読む）。
@MainActor
@Observable
final class ARController {
    enum Tracking: Equatable {
        case normal
        case limited(String)
        case unavailable
    }

    enum Mode {
        case play
        case make
    }

    /// 置く場所に向けている面
    enum AimSurface: Equatable {
        /// ARKit が見つけた横の面（机・台など）
        case table
        case floor
        case wall
        /// まだ面として見つけていない（形から推し量った面。床と机をまちがえることがある）
        case estimated
    }

    /// 見つめている・近づいている途中
    struct Sensing: Equatable {
        enum Kind { case look, approach }
        var kind: Kind
        /// 0〜1（1 で動く）。細かく変わると画面が重くなるので 0.05 きざみ
        var progress: Double
    }

    // MARK: しきい値（★仮：ARLab の結果で埋める。ar.md）

    /// 「見ている」の向きのずれ（★仮）
    static let lookAngleDeg: Float = 10
    /// 近くに並んだ 2 つで、今見ている物のままにする角度の差（★仮）
    static let lookKeepDeg = 3.0
    /// 画面の上でこれより近い物は、重なっているとみなす（★仮、pt）
    static let overlapRadius: CGFloat = 30
    /// こする 1 往復の片道の最小の長さ（★仮）
    static let rubMinLength: CGFloat = 30
    /// 振った（★仮、g）
    static let shakeAcceleration = 2.2
    /// 床が見つかっていないときの、始めたときのスマホの高さ（★仮）
    static let assumedStartHeight: Float = 1.3
    /// 手元に置くとき、スマホの位置からどれだけ下に置くか（★仮、m）
    static let handDrop: Float = 0.1
    /// 床からこれより高い横の面は、机・台とみなす（★仮、m）
    static let tableMinHeight: Float = 0.4

    // MARK: 公開する状態

    @ObservationIgnored let arView: ARView
    let isSupported: Bool
    /// 仮想の部屋（遊び方の練習）で動いているか。カメラの代わりに 3D の部屋を描き、スマホの傾きと指で見回す
    private(set) var isVirtual = false
    private(set) var tracking: Tracking = .unavailable
    private(set) var isRelocalizing = false
    private(set) var mappingStatus: ARFrame.WorldMappingStatus = .notAvailable
    private(set) var featurePointCount = 0
    private(set) var lookingAt: String?
    private(set) var peeking: Set<String> = []
    private(set) var isPinching = false
    /// 置き場所 ID → アンカーがある
    private(set) var placedIDs: Set<String> = []

    var mode: Mode = .play
    /// 開いている設置の画面の数（画面が入れ替わるとき、前の画面の後片付けで遊ぶモードに戻らないように）
    @ObservationIgnored var makeScreens = 0
    /// 作るとき：今「ここに置く」を押したら置かれる位置に、半透明の目印を出す（nil なら出さない）
    @ObservationIgnored var placementPreview: (mode: PlaceMode, forwardMeters: Float)?
    /// 作るとき：今置ける（面が見つかっている）か
    private(set) var canPlaceNow = false
    /// 作るとき：「ここに置く」で置かれる面の種類（机・床・壁・まだ見つけていない面）
    private(set) var aimSurface: AimSurface?
    /// 遊ぶとき：見つめる・近づくの「あと少し」（照準の輪に出す）
    private(set) var sensing: Sensing?
    /// 遊んでいる間だけ true（一時停止・シートの間は false）
    var eventsEnabled = false

    @ObservationIgnored var onEvent: ((GameEvent, Sensors) -> Void)?
    @ObservationIgnored var onTapPlace: ((String) -> Void)?

    // MARK: 中身

    @ObservationIgnored private var course: Course?
    @ObservationIgnored private var anchorEntities: [String: AnchorEntity] = [:]
    @ObservationIgnored private var planeEntities: [UUID: (anchor: AnchorEntity, extent: SIMD4<Float>)] = [:]
    /// 作るときに見せる、見つけた面のうすい色（どこが面として分かっているかを見せる）
    @ObservationIgnored private var planeVisuals: [UUID: (anchor: AnchorEntity, shape: PlaneShape)] = [:]
    @ObservationIgnored private var contents: [String: Entity] = [:]
    @ObservationIgnored private var billboards: [Entity] = []
    @ObservationIgnored private let worldRoot = AnchorEntity(world: .zero)
    @ObservationIgnored private lazy var previewEntity: Entity = {
        let e = EntityFactory.placementPreview()
        e.isEnabled = false
        worldRoot.addChild(e)
        return e
    }()
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var started = false
    @ObservationIgnored private var usingMap = false
    @ObservationIgnored private var floorY: Float?
    @ObservationIgnored private var startCameraY: Float?

    @ObservationIgnored private var lookSeconds: Double = 0
    @ObservationIgnored private var lookSent: Double = 0
    @ObservationIgnored private var approachBuckets: [String: Int] = [:]
    @ObservationIgnored private var lastShake: Double = 0
    @ObservationIgnored private var lastTilt: TiltDirection?
    @ObservationIgnored private var clock: Double = 0
    @ObservationIgnored private var distances: [String: Double] = [:]
    @ObservationIgnored private var phoneHeight: Double?

    // 描く物の覚え
    @ObservationIgnored private var renderInput: (questions: [Question], guides: [GimmickGuide], props: [PropView], state: GameState)?
    /// 今さわると何か起きる置き場所（エンジンが決める）
    @ObservationIgnored private var targets = PlaceTargets()
    /// 最後のタップで謎カードを開いた置き場所。重なった別の謎へ順番に回すため
    @ObservationIgnored var openedCard: String?
    @ObservationIgnored private var markerSelection: String?
    /// そろう絵の破片（置き場所 ID → 破片をまとめた物と、作ったときの値）
    @ObservationIgnored private var alignEntities: [String: (entity: Entity, art: AlignArt)] = [:]
    /// そろう絵の「絵」の画像を読む（画像の名前 → 画像）。コースのフォルダは遊ぶ画面・作る画面が知っている
    @ObservationIgnored var alignImageLoader: ((String) -> UIImage?)?
    /// 物（M8）：物 ID → 板と、作ったときの見た目の鍵
    @ObservationIgnored private var thingEntities: [String: (root: Entity, board: ModelEntity, key: String, center: Float)] = [:]
    /// 画面には出ない物（写真だけ）の場所に出す、いつもの光
    @ObservationIgnored private var thingLights: [String: Entity] = [:]
    /// 物の今の状態（エンジンが返したもの）
    @ObservationIgnored private var thingStates: [String: ThingState] = [:]
    /// 物を毎フレーム動かす
    @ObservationIgnored private var thingUpdate: (any Cancellable)?
    /// 物の位置の計算に使う経過秒（遊ぶ画面が渡す。作る画面では 0）
    @ObservationIgnored var elapsedProvider: (() -> Double)?
    /// 撮る瞬間だけ、写真に写る物を出す（写真だけの物を出し、画面だけの物を隠す）
    @ObservationIgnored var capturing = false

    // こする
    @ObservationIgnored private var rubTarget: String?
    @ObservationIgnored private var rubCount = 0
    @ObservationIgnored private var rubReversals = 0
    @ObservationIgnored private var rubLastPoint: CGPoint = .zero
    @ObservationIgnored private var rubDirection: CGFloat = 0
    @ObservationIgnored private var rubRun: CGFloat = 0
    @ObservationIgnored private var pinchSent = false

    /// Apple 標準の案内（画面が暗くなり「iPhone を動かして開始」と出る）。位置合わせの間だけ使う
    @ObservationIgnored private var coaching: ARCoachingOverlayView?

    init() {
        #if targetEnvironment(simulator)
        arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        isSupported = false
        #else
        arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        isSupported = ARWorldTrackingConfiguration.isSupported
        if isSupported {
            let coaching = ARCoachingOverlayView()
            coaching.session = arView.session
            coaching.goal = .tracking
            coaching.activatesAutomatically = false
            coaching.isHidden = true
            coaching.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            arView.addSubview(coaching)
            self.coaching = coaching
        }
        #endif
        arView.scene.addAnchor(worldRoot)
    }

    // MARK: 始める

    /// セッションを始める。worldMap があれば読み込んで位置を合わせ直す。
    /// 同じ端末でアプリを閉じずに渡したとき（すでに動いている）は、今のアンカーをそのまま使う。
    func start(course: Course, worldMap: Data?) {
        self.course = course
        guard isSupported else { return }
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        config.environmentTexturing = .automatic
        config.isLightEstimationEnabled = true
        var options: ARSession.RunOptions = []
        usingMap = false
        if let worldMap,
           let map = try? NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: worldMap) {
            config.initialWorldMap = map
            options = [.resetTracking, .removeExistingAnchors]
            usingMap = true
            removeAllPlaceEntities()
        }
        if !started || usingMap {
            arView.session.run(config, options: options)
            started = true
            // 前の「ふつう」が残っていると、案内がすぐ消えてしまう
            tracking = .unavailable
            setCoaching(true)
        }
        if motion.isDeviceMotionAvailable && !motion.isDeviceMotionActive {
            motion.deviceMotionUpdateInterval = 1.0 / 20
            motion.startDeviceMotionUpdates()
        }
        startTick()
    }

    /// 案内を出す・消す。自動のままにすると、遊んでいる途中で少し不安定になるたびに画面が暗くなるので、
    /// 位置が合ったら消し、そのあとは出さない（途中の案内は、画面の下の札で出す）
    func setCoaching(_ on: Bool) {
        guard let coaching, coaching.isHidden == on else { return }
        coaching.activatesAutomatically = on
        coaching.setActive(on, animated: false)
        coaching.isHidden = !on
    }

    /// 動いているか（作る人から渡されたか）
    var isRunning: Bool { started }

    func setCourse(_ course: Course) {
        self.course = course
    }

    private func startTick() {
        guard tickTask == nil else { return }
        tickTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                self?.tick(dt: 0.1)
            }
        }
    }

    // MARK: 1 秒に 10 回

    private func tick(dt: Double) {
        clock += dt
        let cam: simd_float4x4
        var arFrame: ARFrame?
        if isVirtual {
            guard let vc = virtualCamera else { return }
            cam = vc.transformMatrix(relativeTo: nil)
        } else {
            guard let frame = arView.session.currentFrame else { return }
            arFrame = frame
            cam = frame.camera.transform
            trackSession(frame)
        }
        tickCommon(cam: cam, frame: arFrame, dt: dt)
    }

    /// AR の追跡の状態と、見つけた面・アンカーを取りこむ
    private func trackSession(_ frame: ARFrame) {
        // 画面が 1 秒に 10 回描き直されないよう、値が変わったときだけ書き換える
        let newTracking: Tracking
        var relocalizing = false
        switch frame.camera.trackingState {
        case .normal:
            newTracking = .normal
        case .notAvailable:
            newTracking = .unavailable
        case .limited(let reason):
            switch reason {
            case .excessiveMotion: newTracking = .limited("速すぎ")
            case .insufficientFeatures: newTracking = .limited("特徴が少ない")
            case .relocalizing: newTracking = .limited("位置を探している")
            case .initializing: newTracking = .limited("準備中")
            @unknown default: newTracking = .limited("不安定")
            }
            relocalizing = reason == .relocalizing
        }
        if tracking != newTracking { tracking = newTracking }
        if newTracking == .normal { setCoaching(false) }
        if isRelocalizing != relocalizing { isRelocalizing = relocalizing }
        if mappingStatus != frame.worldMappingStatus { mappingStatus = frame.worldMappingStatus }
        // 特徴点の数は位置合わせの画面でだけ使う。細かく変わるので 50 個単位にする
        let points = (frame.rawFeaturePoints?.points.count ?? 0) / 50 * 50
        if featurePointCount != points { featurePointCount = points }

        updateAnchors(frame.anchors)
        updateFloor(frame.anchors)
    }

    private func tickCommon(cam: simd_float4x4, frame: ARFrame?, dt: Double) {
        let camPos = cam.translation
        if startCameraY == nil { startCameraY = camPos.y }

        // カードなどをカメラに向ける
        for e in billboards where e.parent != nil {
            let p = e.position(relativeTo: nil)
            // 文字などは立てたまま左右だけ、謎の光は上下にも向ける（真上から見ると向きが決まらないので、そのときは前のまま）
            let isLight = e.name == EntityFactory.lightName
            if isLight, hypot(p.x - camPos.x, p.z - camPos.z) < 0.02 { continue }
            let away = SIMD3<Float>(2 * p.x - camPos.x, isLight ? 2 * p.y - camPos.y : p.y, 2 * p.z - camPos.z)
            e.look(at: away, from: p, relativeTo: nil)
        }

        let forward = -SIMD3<Float>(cam.columns.2.x, cam.columns.2.y, cam.columns.2.z)
        phoneHeight = Double(camPos.y - (floorY ?? (startCameraY ?? camPos.y) - Self.assumedStartHeight))
        var lookAngles: [String: Double] = [:]
        var newPeeking: Set<String> = []
        for (id, anchor) in anchorEntities {
            let p = anchor.position(relativeTo: nil)
            let toPlace = p - camPos
            let d = simd_length(toPlace)
            distances[id] = Double(d)
            let angle = Self.angleDeg(forward, toPlace)

            // 覗かないと見えない
            if mode == .play, let rule = course?.place(id)?.view {
                let ok = viewRuleSatisfied(rule, distance: d, forward: forward)
                anchor.isEnabled = ok
                if ok { newPeeking.insert(id) }
            } else {
                anchor.isEnabled = true
            }
            if anchor.isEnabled, d < 6, angle < Self.lookAngleDeg {
                lookAngles[id] = Double(angle)
            }
        }

        if let frame { updatePreview(frame) }
        guard mode == .play else {
            if sensing != nil { sensing = nil }
            return
        }

        // 送れない間（カードを開いているときなど）の「覗いた」は残しておき、送れるようになったら送る
        var sentPeeking = peeking.intersection(newPeeking)
        for id in newPeeking.subtracting(peeking) where canEmit {
            sentPeeking.insert(id)
            emit(.peek(target: id))
        }
        if peeking != sentPeeking { peeking = sentPeeking }

        // 見ている
        let best = PlacePicker.look(angles: lookAngles, now: targets.look, current: lookingAt, keepWithin: Self.lookKeepDeg)
        if best == lookingAt, let id = lookingAt {
            lookSeconds += dt
            if lookSeconds - lookSent >= 0.5 {
                lookSent = lookSeconds
                emit(.lookAt(target: id, seconds: (lookSeconds * 10).rounded() / 10))
            }
        } else {
            if lookingAt != best { lookingAt = best }
            lookSeconds = 0
            lookSent = 0
        }

        // 近づいた（10cm 近づくごとに送る）
        for (id, d) in distances where d < 3 {
            let bucket = Int(d * 10)
            if let last = approachBuckets[id], bucket < last {
                // 送れない間は覚えを変えない（カードを閉じたあとに、近くの別の謎も反応するように）
                guard canEmit else { continue }
                emit(.approach(target: id, distance: (d * 100).rounded() / 100))
            }
            approachBuckets[id] = bucket
        }

        updateSensing(angles: lookAngles)

        // 振った・傾けた（★仮のしきい値）
        if let m = motion.deviceMotion {
            let a = m.userAcceleration
            if (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot() > Self.shakeAcceleration, clock - lastShake > 1.5 {
                lastShake = clock
                emit(.shake)
            }
            let g = m.gravity
            let tilt: TiltDirection? =
                g.z > 0.85 ? .faceDown : g.x < -0.75 ? .left : g.x > 0.75 ? .right : g.z < -0.85 ? .back : g.y > 0.6 ? .forward : nil
            if tilt != lastTilt {
                lastTilt = tilt
                if let tilt { emit(.tilt(direction: tilt)) }
            }
        }
    }

    /// 見つめる・近づくの途中を、照準の輪で見せる。見つめるを先にする。
    /// 近づくは、その物の方を向いていて、あと 1m 以内のときだけ（どこに何があるかを教えすぎないように）
    private func updateSensing(angles: [String: Double]) {
        var next: Sensing?
        if canEmit, let id = lookingAt, let need = targets.lookSeconds[id], need > 0 {
            next = Sensing(kind: .look, progress: min(1, lookSeconds / need))
        } else if canEmit {
            let near = targets.approachDistance.compactMap { id, need -> Double? in
                guard let d = distances[id], let a = angles[id] ?? approachAngle(id), a < 30 else { return nil }
                let left = d - need
                return left < 1 ? max(0, min(1, 1 - left)) : nil
            }
            if let best = near.max() { next = Sensing(kind: .approach, progress: best) }
        }
        if var n = next { n.progress = (n.progress * 20).rounded() / 20; next = n }
        if sensing != next { sensing = next }
    }

    /// 近づく物の方を向いているか（見ている角度の覚えは 10° までなので、ここで測り直す）
    private func approachAngle(_ id: String) -> Double? {
        guard let cam = arView.session.currentFrame?.camera.transform, let anchor = anchorEntities[id], anchor.isEnabled else { return nil }
        let forward = -SIMD3<Float>(cam.columns.2.x, cam.columns.2.y, cam.columns.2.z)
        return Double(Self.angleDeg(forward, anchor.position(relativeTo: nil) - cam.translation))
    }

    static func angleDeg(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        let la = simd_length(a), lb = simd_length(b)
        guard la > 0, lb > 0 else { return 180 }
        return acos(max(-1, min(1, simd_dot(a, b) / (la * lb)))) * 180 / .pi
    }

    private func viewRuleSatisfied(_ rule: ViewRule, distance: Float, forward: SIMD3<Float>) -> Bool {
        if let max = rule.maxDistance, Double(distance) > max { return false }
        if let h = phoneHeight {
            if let lo = rule.minHeight, h < lo { return false }
            if let hi = rule.maxHeight, h > hi { return false }
        }
        if let dir = rule.direction, dir.count == 3, let maxAngle = rule.maxAngleDeg {
            let v = SIMD3<Float>(Float(dir[0]), Float(dir[1]), Float(dir[2]))
            if Double(Self.angleDeg(forward, v)) > maxAngle { return false }
        }
        return true
    }

    private func updateFloor(_ anchors: [ARAnchor]) {
        let ys = anchors.compactMap { a -> Float? in
            guard let p = a as? ARPlaneAnchor, p.alignment == .horizontal else { return nil }
            return a.transform.translation.y
        }
        if let lowest = ys.min(), let camY = startCameraY, lowest < camY - 0.5 {
            floorY = lowest
        }
    }

    // MARK: アンカー

    private func updateAnchors(_ anchors: [ARAnchor]) {
        var changed = false
        var names: Set<String> = []
        for a in anchors {
            if let name = a.name, name.hasPrefix("place:") {
                let id = String(name.dropFirst("place:".count))
                names.insert(id)
                if anchorEntities[id] == nil {
                    let e = AnchorEntity(anchor: a)
                    e.name = name
                    arView.scene.addAnchor(e)
                    anchorEntities[id] = e
                    changed = true
                }
            } else if let plane = a as? ARPlaneAnchor {
                if plane.alignment == .horizontal { updateOcclusionPlane(plane) }
                updatePlaneVisual(plane)
            }
        }
        // まとめられて消えた面の色を外す。面に置くときだけ見せる（手元に置くときは要らない）
        let showPlanes = mode == .make && placementPreview?.mode == .surface
        let planeIDs = Set(anchors.compactMap { ($0 as? ARPlaneAnchor)?.identifier })
        for (id, v) in planeVisuals {
            if !planeIDs.contains(id) {
                v.anchor.removeFromParent()
                planeVisuals[id] = nil
            } else if v.anchor.isEnabled != showPlanes {
                v.anchor.isEnabled = showPlanes
            }
        }
        // 位置合わせが済んだら、地図になかった置き場所をデータの位置で足す
        if mode == .play, let course, !(usingMap && isRelocalizing), tracking == .normal || !usingMap {
            for p in course.places where !names.contains(p.id) && anchorEntities[p.id] == nil {
                if let t = simd_float4x4(doubles: p.transform), p.transform != Place.identity {
                    arView.session.add(anchor: ARAnchor(name: "place:\(p.id)", transform: t))
                }
            }
        }
        updatePlacedIDs()
        if changed { redraw() }
    }

    /// 平面の隠し板：見つけた横の面に、透明だが後ろを隠す板を置く
    private func updateOcclusionPlane(_ plane: ARPlaneAnchor) {
        let extent = SIMD2(plane.planeExtent.width, plane.planeExtent.height)
        // 大きさだけでなく、真ん中の位置が動いたときも作り直す（古い位置のままだと、ずれた所を隠してしまう）
        let key = SIMD4(extent.x, extent.y, plane.center.x, plane.center.z)
        if let existing = planeEntities[plane.identifier], simd_distance(existing.extent, key) < 0.05 { return }
        planeEntities[plane.identifier]?.anchor.removeFromParent()
        let anchor = AnchorEntity(anchor: plane)
        let board = ModelEntity(mesh: .generatePlane(width: extent.x, depth: extent.y), materials: [OcclusionMaterial()])
        board.position = [plane.center.x, -0.005, plane.center.z]
        board.orientation = simd_quatf(angle: plane.planeExtent.rotationOnYAxis, axis: [0, 1, 0])
        anchor.addChild(board)
        arView.scene.addAnchor(anchor)
        planeEntities[plane.identifier] = (anchor, key)
    }

    /// 見つけた面に、うすい色の板を置く（作るときだけ見せる）。机・台は金色、床は青、壁は白
    private func updatePlaneVisual(_ plane: ARPlaneAnchor) {
        let extent = SIMD2(plane.planeExtent.width, plane.planeExtent.height)
        let kind = surface(of: plane)
        let shape = PlaneShape(extent: extent, center: plane.center, rotation: plane.planeExtent.rotationOnYAxis, kind: kind)
        // 形・位置・向き・種類のどれかが少しでも変わったら描き直す（古い形のままだと、机とずれて見える）
        if let v = planeVisuals[plane.identifier], v.shape.isClose(to: shape) { return }
        planeVisuals[plane.identifier]?.anchor.removeFromParent()
        let color: UIColor = switch kind {
        case .table: UIColor(PlayStyle.gold)
        case .floor: UIColor(PlayStyle.blue)
        default: .white
        }
        var material = UnlitMaterial(color: color)
        material.blending = .transparent(opacity: .init(floatLiteral: kind == .table ? 0.35 : 0.18))
        let anchor = AnchorEntity(anchor: plane)
        let board = ModelEntity(mesh: .generatePlane(width: extent.x, depth: extent.y, cornerRadius: 0.02), materials: [material])
        board.position = [plane.center.x, 0.002, plane.center.z]
        board.orientation = simd_quatf(angle: plane.planeExtent.rotationOnYAxis, axis: [0, 1, 0])
        anchor.addChild(board)
        anchor.isEnabled = mode == .make && placementPreview?.mode == .surface
        arView.scene.addAnchor(anchor)
        planeVisuals[plane.identifier] = (anchor, shape)
    }

    /// 見つけた面が、机・床・壁のどれか。ARKit の分類（LiDAR なしでも使える）を先に、なければ床からの高さで決める
    private func surface(of plane: ARPlaneAnchor) -> AimSurface {
        if plane.alignment == .vertical { return .wall }
        switch plane.classification {
        case .floor: return .floor
        case .table, .seat: return .table
        case .wall, .door, .window: return .wall
        default: break
        }
        // 床の高さ：見つけた一番低い面と、始めたときのスマホの高さから考えた床の、低い方。
        // （床をまだ見つけていないと、机を床と取りちがえることがあるため）
        let y = plane.transform.translation.y
        let assumed = startCameraY.map { $0 - Self.assumedStartHeight }
        guard let floor = [floorY, assumed].compactMap({ $0 }).min() else { return .table }
        return y - floor < Self.tableMinHeight ? .floor : .table
    }

    private func removeAllPlaceEntities() {
        for e in anchorEntities.values { e.removeFromParent() }
        anchorEntities = [:]
        alignEntities = [:]
        contents = [:]
        billboards = []
        for e in worldRoot.children { e.removeFromParent() }
    }

    private func updatePlacedIDs() {
        let ids = Set(anchorEntities.keys)
        if placedIDs != ids { placedIDs = ids }
    }

    private func sessionAnchor(_ id: String) -> ARAnchor? {
        arView.session.currentFrame?.anchors.first { $0.name == "place:\(id)" }
    }

    // MARK: 置く（作る人）

    /// 置き方に合わせてアンカーを置き、位置と向き（数 16 個）を返す。置けなければ nil。
    func placeAnchor(id: String, mode: PlaceMode, forwardMeters: Float = 0.3) -> [Double]? {
        guard let frame = arView.session.currentFrame,
              let transform = targetTransform(mode: mode, forwardMeters: forwardMeters, frame: frame) else { return nil }
        setAnchor(id: id, transform: transform)
        // 置けたことが分かるよう、ぶるっと震わせて目印を弾ませる
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if let marker = anchorEntities[id]?.children.first { pulse(marker, scale: 1.8) }
        return transform.doubles
    }

    /// 置き方ごとの、置く位置と向き。前方・手元は傾けず、水平の向きだけカメラに合わせる
    private func targetTransform(mode: PlaceMode, forwardMeters: Float, frame: ARFrame) -> simd_float4x4? {
        let cam = frame.camera.transform
        switch mode {
        case .surface:
            return surfaceHit()?.transform
        case .forward, .hand:
            let forward = -SIMD3<Float>(cam.columns.2.x, cam.columns.2.y, cam.columns.2.z)
            // 手元：スマホの位置から少し下に置く（持っている手より下、置きたい物の上あたりに出るように）
            let position = cam.translation + (mode == .forward ? forward * forwardMeters : [0, -Self.handDrop, 0])
            var flat = SIMD3<Float>(forward.x, 0, forward.z)
            flat = simd_length(flat) > 0.001 ? simd_normalize(flat) : [0, 0, -1]
            // -Z を前に向ける
            let yaw = atan2(-flat.x, -flat.z)
            var t = simd_float4x4(simd_quatf(angle: yaw, axis: [0, 1, 0]))
            t.columns.3 = SIMD4(position, 1)
            return t
        }
    }

    /// 画面の真ん中の先にある面。見つけた面（机など）を先にする。
    /// 推し量った面だけで決めると、模様の少ない机を素通りして床に当たることがある
    private func surfaceHit() -> (transform: simd_float4x4, surface: AimSurface)? {
        let center = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        if let query = arView.makeRaycastQuery(from: center, allowing: .existingPlaneGeometry, alignment: .any),
           let hit = arView.session.raycast(query).first {
            let kind = (hit.anchor as? ARPlaneAnchor).map(surface(of:)) ?? .estimated
            return (hit.worldTransform, kind)
        }
        if let query = arView.makeRaycastQuery(from: center, allowing: .estimatedPlane, alignment: .any),
           let hit = arView.session.raycast(query).first {
            return (hit.worldTransform, .estimated)
        }
        return nil
    }

    private func updatePreview(_ frame: ARFrame) {
        guard mode == .make, let preview = placementPreview else {
            if previewEntity.isEnabled { previewEntity.isEnabled = false }
            if canPlaceNow { canPlaceNow = false }
            if aimSurface != nil { aimSurface = nil }
            return
        }
        let aim = preview.mode == .surface ? surfaceHit()?.surface : nil
        if aimSurface != aim { aimSurface = aim }
        // 手元はスマホそのものの位置なので、目印は出さない（置けるのは常に）
        let t = targetTransform(mode: preview.mode, forwardMeters: preview.forwardMeters, frame: frame)
        let can = t != nil && tracking == .normal
        if canPlaceNow != can { canPlaceNow = can }
        if let t, preview.mode != .hand {
            previewEntity.setTransformMatrix(t, relativeTo: nil)
            if !previewEntity.isEnabled { previewEntity.isEnabled = true }
        } else if previewEntity.isEnabled {
            previewEntity.isEnabled = false
        }
    }

    /// 微調整（上下・前後・左右に動かす。前後・左右はカメラの向きを水平にしたもの）
    func nudge(id: String, up: Float = 0, forward: Float = 0, right: Float = 0) -> [Double]? {
        guard let anchor = sessionAnchor(id), let cam = arView.session.currentFrame?.camera.transform else { return nil }
        var f = -SIMD3<Float>(cam.columns.2.x, 0, cam.columns.2.z)
        f = simd_length(f) > 0 ? simd_normalize(f) : [0, 0, -1]
        let r = SIMD3<Float>(-f.z, 0, f.x)
        let offset = SIMD3<Float>(0, up, 0) + f * forward + r * right
        var t = anchor.transform
        t.columns.3 += SIMD4(offset, 0)
        setAnchor(id: id, transform: t)
        return t.doubles
    }

    func removeAnchor(id: String) {
        if let a = sessionAnchor(id) { arView.session.remove(anchor: a) }
        if let old = anchorEntities[id] {
            // 古いアンカーに付いていた物は、覚えからも消す（新しいアンカーに付け直すため）
            for (key, e) in contents where e.parent === old {
                e.removeFromParent()
                contents[key] = nil
            }
        }
        anchorEntities[id]?.removeFromParent()
        anchorEntities[id] = nil
        alignEntities[id] = nil
        updatePlacedIDs()
    }

    private func setAnchor(id: String, transform: simd_float4x4) {
        removeAnchor(id: id)
        let a = ARAnchor(name: "place:\(id)", transform: transform)
        arView.session.add(anchor: a)
        let e = AnchorEntity(anchor: a)
        e.name = "place:\(id)"
        arView.scene.addAnchor(e)
        anchorEntities[id] = e
        updatePlacedIDs()
        redraw()
    }

    // MARK: 覚える（部屋の地図）

    var canSaveMap: Bool { mappingStatus == .mapped }

    /// 部屋の地図と、位置合わせの案内に使う写真
    func captureRoom() async throws -> (map: Data, snapshot: Data?) {
        let session = arView.session
        let map: Data = try await withCheckedThrowingContinuation { cont in
            session.getCurrentWorldMap { map, error in
                if let map, let data = try? NSKeyedArchiver.archivedData(withRootObject: map, requiringSecureCoding: true) {
                    cont.resume(returning: data)
                } else {
                    cont.resume(throwing: error ?? CocoaError(.fileWriteUnknown))
                }
            }
        }
        let snapshot: Data? = await withCheckedContinuation { cont in
            arView.snapshot(saveToHDR: false) { image in
                cont.resume(returning: image?.jpegData(compressionQuality: 0.7))
            }
        }
        return (map, snapshot)
    }

    // MARK: できごと

    /// 追跡が不安定な間は送らない（位置がずれているかもしれないため）
    private var canEmit: Bool { eventsEnabled && mode == .play && tracking == .normal }

    private func emit(_ event: GameEvent) {
        guard canEmit else { return }
        onEvent?(event, currentSensors())
    }

    func currentSensors() -> Sensors {
        Sensors(lookingAt: lookingAt, distances: distances, phoneHeight: phoneHeight)
    }

    // MARK: 指の操作

    /// 指の下にある置き場所（手前から）と、画面の上で近い置き場所（近い順）
    private func candidates(at point: CGPoint, radius: CGFloat) -> (direct: [String], near: [String]) {
        var direct: [String] = []
        for hit in arView.hitTest(point, query: .all, mask: .all).sorted(by: { $0.distance < $1.distance }) {
            var e: Entity? = hit.entity
            while let cur = e {
                if cur.name.hasPrefix("place:") {
                    let id = String(cur.name.dropFirst("place:".count))
                    if !direct.contains(id) { direct.append(id) }
                    break
                }
                e = cur.parent
            }
        }
        let near = anchorEntities.keys.compactMap { id in screenDistance(id, to: point).map { (id, $0) } }
            .filter { $0.1 < radius }.sorted { ($0.1, $0.0) < ($1.1, $1.0) }.map(\.0)
        return (direct, near)
    }

    /// 画面の上での近さ。置いた点と、そこに出ている物（持ち上げた光など）のうち近い方
    private func screenDistance(_ id: String, to point: CGPoint) -> CGFloat? {
        guard let anchor = anchorEntities[id], anchor.isEnabled else { return nil }
        let cam = arView.cameraTransform
        let forward = cam.rotation.act([0, 0, -1])
        return ([anchor] + anchor.children.map { $0 }).compactMap { e -> CGFloat? in
            let p = e.position(relativeTo: nil)
            // カメラの後ろの物は、画面の上の位置が当てにならない
            guard simd_dot(p - cam.translation, forward) > 0, let s = arView.project(p) else { return nil }
            return hypot(s.x - point.x, s.y - point.y)
        }.min()
    }

    /// 画面の点にある置き場所。いくつもあれば、now（今反応する物）を先にする
    func place(at point: CGPoint, radius: CGFloat = 60, now: Set<String> = []) -> String? {
        let c = candidates(at: point, radius: radius)
        return PlacePicker.pick(direct: c.direct, near: c.near, now: now)
    }

    func handleTap(at point: CGPoint) {
        let c = candidates(at: point, radius: 60)
        let playing = mode == .play
        guard var id = PlacePicker.pick(direct: c.direct, near: c.near, now: playing ? targets.tap : [], hints: playing ? targets.hints : []) else { return }
        // さっき開いた謎（作るときは、選んでいる場所）とほとんど同じ所に別の物があれば、そちらに回す
        if id == (playing ? openedCard : markerSelection), let here = screenPoint(of: id) {
            let overlapping = anchorEntities.keys.filter { other in
                (!playing || targets.tap.contains(other)) && (screenDistance(other, to: here) ?? .infinity) < Self.overlapRadius
            }
            id = PlacePicker.next(after: id, in: Set(overlapping))
        }
        openedCard = nil
        if playing { emit(.tap(target: id)) }
        onTapPlace?(id)
    }

    /// こする：指の動きの向きが反対になった回数を数える（1 往復＝1 回）
    func handlePan(_ state: UIGestureRecognizer.State, at point: CGPoint) {
        switch state {
        case .began where isVirtual && place(at: point, radius: 104, now: targets.rub) == nil:
            // 仮想の部屋では、こする所でなければ、指でなぞって見回す
            lookLast = point
        case .changed where lookLast != nil:
            if let last = lookLast {
                lookYaw += Float(point.x - last.x) * 0.006
                lookPitch = min(1.2, max(-1.2, lookPitch + Float(point.y - last.y) * 0.006))
            }
            lookLast = point
        case .ended where lookLast != nil, .cancelled where lookLast != nil:
            lookLast = nil
        case .began:
            rubTarget = place(at: point, radius: 104, now: targets.rub)
            rubCount = 0
            rubReversals = 0
            rubLastPoint = point
            rubDirection = 0
            rubRun = 0
        case .changed:
            guard let target = rubTarget else { return }
            let dx = point.x - rubLastPoint.x, dy = point.y - rubLastPoint.y
            rubLastPoint = point
            let step = abs(dx) >= abs(dy) ? dx : dy
            guard step != 0 else { return }
            let dir: CGFloat = step > 0 ? 1 : -1
            // 置き場所の上（まわり 24pt の余白つき）でだけ数える
            // 近くの別の謎と重なっていても、その謎の上なら数える
            let c = candidates(at: point, radius: 104)
            let onTarget = c.direct.contains(target) || c.near.contains(target)
            if dir == rubDirection || rubDirection == 0 {
                rubRun += abs(step)
                rubDirection = dir
            } else {
                if rubRun >= Self.rubMinLength && onTarget {
                    rubReversals += 1
                    if rubReversals % 2 == 0 { countRub(target) }
                }
                rubDirection = dir
                rubRun = abs(step)
            }
        case .ended, .cancelled:
            if let target = rubTarget, rubReversals % 2 == 1, rubRun >= Self.rubMinLength {
                countRub(target)
            }
            rubTarget = nil
        default:
            break
        }
    }

    private func countRub(_ target: String) {
        rubCount += 1
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        // みがくほど、ほこりが小さくなって中の宝が見えてくる
        anchorEntities[target]?.findEntity(named: "dust")?.scale = SIMD3(repeating: max(0.4, 1 - Float(rubCount) * 0.2))
        emit(.rub(target: target, count: rubCount))
    }

    /// 拡大：見ている間に 2 本指で 1.5 倍以上広げた
    func handlePinch(_ state: UIGestureRecognizer.State, scale: CGFloat) {
        switch state {
        case .began:
            isPinching = true
            pinchSent = false
        case .changed:
            if scale >= 1.5, !pinchSent {
                pinchSent = true
                let center = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
                if let target = lookingAt ?? place(at: center, radius: 90, now: targets.look) {
                    emit(.pinch(target: target))
                }
            }
        default:
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1))
                self?.isPinching = false
            }
        }
    }

    /// 画面の上の、置き場所の位置（吹き出し・矢印に使う）
    func screenPoint(of id: String) -> CGPoint? {
        guard let a = anchorEntities[id], a.isEnabled else { return nil }
        return arView.project(a.position(relativeTo: nil))
    }

    // MARK: 空中ペンの線（部屋の中の位置で覚えて、画面には 2D で描く）

    /// 置き場所の、部屋の中の位置
    func worldPosition(of id: String) -> SIMD3<Float>? {
        guard let a = anchorEntities[id], a.isEnabled else { return nil }
        return a.position(relativeTo: nil)
    }

    /// 画面の点から、カメラの前 depth m の部屋の中の位置
    func worldPoint(screen point: CGPoint, depth: Float) -> SIMD3<Float>? {
        guard let ray = arView.ray(through: point) else { return nil }
        return ray.origin + simd_normalize(ray.direction) * depth
    }

    /// 線を描く深さ：指の近くに置き場所があれば、その光と同じ深さ。なければ 1m（★仮）
    func penDepth(near point: CGPoint) -> Float {
        let cam = arView.cameraTransform
        let forward = cam.rotation.act([0, 0, -1])
        let near = anchorEntities.values.compactMap { a -> (CGFloat, Float)? in
            guard a.isEnabled else { return nil }
            let p = a.position(relativeTo: nil)
            let d = simd_dot(p - cam.translation, forward)
            guard d > 0.1, let s = arView.project(p) else { return nil }
            return (hypot(s.x - point.x, s.y - point.y), d)
        }.filter { $0.0 < 160 }.min { $0.0 < $1.0 }
        return near?.1 ?? 1.0
    }

    /// 部屋の中の位置を、今の画面の点にする。カメラの後ろなら nil
    func project(world p: SIMD3<Float>) -> CGPoint? {
        let cam = arView.cameraTransform
        guard simd_dot(p - cam.translation, cam.rotation.act([0, 0, -1])) > 0.05 else { return nil }
        return arView.project(p)
    }

    // MARK: 仮想の部屋（遊び方の練習）

    @ObservationIgnored private var virtualRoot: Entity?
    @ObservationIgnored private var virtualCamera: PerspectiveCamera?
    @ObservationIgnored private var virtualUpdate: (any Cancellable)?
    /// 指で回した分（左右・上下）
    @ObservationIgnored private var lookYaw: Float = 0
    @ObservationIgnored private var lookPitch: Float = 0
    @ObservationIgnored private var lookLast: CGPoint?
    /// はじめのスマホの向きを、部屋の決めた向きにそろえるための回転
    @ObservationIgnored private var headingOffset: Float?

    /// 仮想の部屋で始める。startYaw：はじめに向いている向き（0 で奥の壁、マイナスで右）
    func startVirtual(course: Course, startYaw: Float) {
        self.course = course
        if started {
            arView.session.pause()
            started = false
        }
        setCoaching(false)
        removeAllPlaceEntities()
        arView.cameraMode = .nonAR
        arView.environment.background = .color(VirtualRoom.background)
        let room = VirtualRoom.make()
        worldRoot.addChild(room)
        virtualRoot = room
        let cam = PerspectiveCamera()
        cam.camera.fieldOfViewInDegrees = VirtualRoom.fieldOfView
        cam.position = VirtualRoom.eye
        worldRoot.addChild(cam)
        virtualCamera = cam
        lookYaw = startYaw
        lookPitch = 0
        headingOffset = nil
        startCameraY = nil
        for p in course.places {
            guard let t = simd_float4x4(doubles: p.transform) else { continue }
            let e = AnchorEntity(world: t)
            e.scale = SIMD3(repeating: VirtualRoom.markScale)
            e.name = "place:\(p.id)"
            arView.scene.addAnchor(e)
            anchorEntities[p.id] = e
        }
        isVirtual = true
        tracking = .normal
        if motion.isDeviceMotionAvailable && !motion.isDeviceMotionActive {
            motion.deviceMotionUpdateInterval = 1.0 / 60
            motion.startDeviceMotionUpdates(using: .xArbitraryZVertical)
        }
        // 見回しは毎フレーム（1 秒に 10 回の tick では、かくかくする）
        virtualUpdate = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateVirtualCamera() }
        }
        updateVirtualCamera()
        updatePlacedIDs()
        startTick()
        redraw()
    }

    /// 仮想の部屋をやめて、ふつうの AR に戻す（次に start したときにカメラから始める）
    func stopVirtual() {
        guard isVirtual else { return }
        isVirtual = false
        virtualUpdate?.cancel()
        virtualUpdate = nil
        virtualRoot = nil
        virtualCamera = nil
        removeAllPlaceEntities()
        updatePlacedIDs()
        tracking = .unavailable
        #if !targetEnvironment(simulator)
        arView.cameraMode = .ar
        arView.environment.background = .cameraFeed()
        #endif
    }

    /// スマホの傾き（ジャイロ）と指で回した分から、仮想のカメラの向きを決める
    private func updateVirtualCamera() {
        guard let cam = virtualCamera else { return }
        var device = simd_quatf(angle: 0, axis: [0, 1, 0])
        if let m = motion.deviceMotion {
            let a = m.attitude.quaternion
            // 傾きの基準（z が上）を、部屋の向き（y が上・奥が -z）に直す
            let world = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
                * simd_quatf(ix: Float(a.x), iy: Float(a.y), iz: Float(a.z), r: Float(a.w))
            if headingOffset == nil {
                let f = world.act([0, 0, -1])
                headingOffset = -atan2(-f.x, -f.z)
            }
            device = simd_quatf(angle: headingOffset ?? 0, axis: [0, 1, 0]) * world
        }
        cam.orientation = simd_quatf(angle: lookYaw, axis: [0, 1, 0]) * device * simd_quatf(angle: lookPitch, axis: [1, 0, 0])
    }

    // MARK: 遊ぶときに出す物

    /// 遊びの状態から、AR の中の物をそろえる（何度呼んでもよい）
    func render(questions: [Question], guides: [GimmickGuide], props: [PropView], targets: PlaceTargets, state: GameState) {
        self.targets = targets
        renderInput = (questions, guides, props, state)
        redraw()
    }

    /// 作るときの目印
    func showMarkers(selected: String?) {
        markerSelection = selected
        redraw()
    }

    private func redraw() {
        guard let course else { return }
        var desired: [String: (place: String?, make: () -> Entity, billboard: Bool)] = [:]
        /// 置き場所からの高さ（書いてなければ 6cm）
        var heights: [String: Float] = [:]

        if mode == .make {
            for p in course.places {
                let sel = p.id == markerSelection
                // 目印の名前に、そこに置く謎の名前も添える（どの謎の場所か分かるように）
                let q = course.turns.flatMap(\.questions).first { $0.place == p.id }?.title
                    ?? (course.finale.place == p.id ? "大謎" : nil)
                let label = q.map { "\(p.label)・\($0)" } ?? p.label
                desired["m:\(p.id):\(label):\(sel)"] = (p.id, { EntityFactory.marker(label: label, selected: sel) }, true)
            }
        } else if let input = renderInput {
            // 宝箱などの形がある場所では、光とことばをその上に出す（中にめりこまないように）
            let shaped = Dictionary(input.state.visible.compactMap { e -> (String, String)? in
                if case .show(let p, .model(let m)) = e.action { (p, m) } else { nil }
            }, uniquingKeysWith: { a, _ in a })
            let opened = Set(course.gimmicks.filter { input.state.fired.contains($0.id) }.flatMap(\.actions)
                .compactMap { if case .effect(_, let p) = $0 { p } else { nil } })
            for g in input.guides {
                let key = "g:\(g.gimmick)"
                desired[key] = (g.place, { EntityFactory.bubble() }, true)
                heights[key] = shaped[g.place].map { $0 == "chest" ? 0.32 : 0.17 } ?? 0.07
            }
            for q in input.questions {
                guard let place = q.place else { continue }
                let solved = input.state.isSolved(q.id)
                let key = "q:\(q.id):\(solved)"
                let uv = course.reveal(of: q.id)?.style == .blacklight
                desired[key] = (place, { EntityFactory.light(solved: solved, uv: uv) }, true)
                if let m = shaped[place] { heights[key] = m == "chest" ? 0.34 : 0.18 }
                // 時刻で変わる物と同じ場所なら、その上に出す
                if input.props.contains(where: { $0.place == place }) { heights[key] = 0.24 }
            }
            // 時刻で姿が変わる物。姿が変わったら作り直す
            for p in input.props {
                let icon = p.item.map { course.item($0)?.icon ?? "📦" }
                let key = "p:\(p.id):\(p.emoji):\(icon ?? "")"
                desired[key] = (p.place, { EntityFactory.prop(p.emoji, item: icon) }, true)
                heights[key] = 0.08
            }
            for entry in input.state.visible {
                let key = "v:\(Self.key(entry))"
                switch entry.action {
                case .show(let place, let what):
                    // 時計で時間を進めた物（氷・日時計・日めくり）は、変わったあとの姿に作り直す
                    let changed = if case .model(let m) = what { ClockScene.allCases.contains { $0.model == m } && opened.contains(place) } else { false }
                    let key = changed ? key + ":changed" : key
                    desired[key] = (place, {
                        switch what {
                        case .item(let i): EntityFactory.item(course.item(i))
                        case .question(let q): EntityFactory.light(solved: input.state.isSolved(q))
                        case .model(let m): EntityFactory.model(m, open: opened.contains(place))
                        }
                    }, { if case .model(let m) = what { m == "switch" || m == "calendar" } else { true } }())
                    if case .model(let m) = what, m == "switch" || m == "calendar" { heights[key] = m == "calendar" ? 0.07 : 0.05 }
                case .showText(let text, let place, let style, _):
                    desired[key] = (place, { EntityFactory.spaceText(text, style: style) }, true)
                case .reveal(let text, let place):
                    let p = entry.progress ?? 1
                    desired[key] = (place, { EntityFactory.text(text, size: 0.08, color: EntityFactory.glow, alpha: p) }, true)
                case .magnify(let text, let place):
                    // 円の外ではとても小さくて読めない
                    desired[key] = (place, { EntityFactory.text(text, size: 0.006, color: .white) }, true)
                case .drawLines:
                    // 線は遊ぶ画面が 2D で描く（PenCanvas）。部屋の中に立体の線は出さない
                    break
                default:
                    break
                }
            }
        }

        // 要らない物を消す
        for (key, e) in contents where desired[key] == nil {
            e.removeFromParent()
            contents[key] = nil
        }
        billboards.removeAll { $0.parent == nil }
        // 足りない物を足す（アンカーがまだなら次の機会に）
        for (key, d) in desired where contents[key] == nil {
            let parent: Entity
            if let place = d.place {
                guard let a = anchorEntities[place] else { continue }
                parent = a
            } else {
                parent = worldRoot
            }
            let e = d.make()
            if d.place != nil {
                // 面に半分埋まらないよう少し持ち上げる（作るときの目印は、置いた点そのものに出す）
                if let height = heights[key], let id = d.place {
                    // 壁に置くと上の向きが変わるので、部屋の上の向きに直してから持ち上げる
                    let turn = (sessionAnchor(id)?.transform).map { simd_quatf($0) } ?? simd_quatf(angle: 0, axis: [0, 1, 0])
                    e.position += turn.inverse.act([0, height, 0]) + [0, 0.03, 0]
                } else if mode == .play {
                    e.position.y += 0.06
                }
                EntityFactory.fitCollision(e)
            }
            parent.addChild(e)
            contents[key] = e
            if d.billboard { billboards.append(e) }
        }
        syncAlign()
        syncThings()
    }

    static func key(_ entry: VisibleEntry) -> String {
        let data = (try? JSONEncoder().encode(entry.action)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        return data + (entry.progress.map { String(format: "%.2f", $0) } ?? "")
    }

    /// 見た目の効果（開く・光る・きらきら・揺れる）
    func playEffect(_ effect: EffectKind, place: String) {
        guard let anchor = anchorEntities[place] else { return }
        let targets = anchor.children.map { $0 }
        if effect == .blacklight { uvSweep(on: anchor) }
        for e in targets {
            switch effect {
            case .open:
                if let lid = e.findEntity(named: "lid") {
                    var t = lid.transform
                    t.rotation = EntityFactory.lidOpen
                    lid.move(to: t, relativeTo: lid.parent, duration: 0.8, timingFunction: .easeOut)
                } else {
                    pulse(e, scale: 1.3)
                }
            case .glow, .sparkle:
                e.findEntity(named: "dust")?.removeFromParent()
                (e.findEntity(named: "lamp") as? ModelEntity)?.model?.materials = [EntityFactory.lampMaterial(on: true)]
                pulse(e, scale: 1.25)
            case .blacklight:
                pulse(e, scale: 1.35)
            case .shake:
                var t = e.transform
                t.translation.x += 0.02
                e.move(to: t, relativeTo: e.parent, duration: 0.1)
                let back = e.transform
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(0.15))
                    e.move(to: back, relativeTo: e.parent, duration: 0.1)
                }
            }
        }
    }

    /// ブラックライトで照らす：紫の光のたまりが広がり、紫のライトが周りを照らして、ゆっくり消える
    private func uvSweep(on anchor: Entity) {
        let root = Entity()
        root.position = [0, 0.06, 0]
        let glow = EntityFactory.uvGlow()
        glow.scale = [0.3, 0.3, 0.3]
        root.addChild(glow)
        var light = PointLightComponent(color: EntityFactory.uvColor, intensity: 0, attenuationRadius: 1.2)
        light.attenuationRadius = 1.2
        root.components.set(light)
        // iOS 17 でも動くように、透け具合は材質で変える
        let base = glow.model?.materials.first as? UnlitMaterial
        anchor.addChild(root)
        billboards.append(root)
        Task { @MainActor in
            let frames = 60  // 約 2 秒
            for i in 0...frames {
                let t = Float(i) / Float(frames)
                // 0〜0.25 で広がって明るく、0.6 から消えていく
                let grow = min(t / 0.25, 1)
                let fade = t < 0.6 ? 1 : max(0, 1 - (t - 0.6) / 0.4)
                let flicker: Float = t < 0.3 ? (i % 4 < 2 ? 1 : 0.75) : 1  // つける瞬間の、ちらつき
                let s = 0.3 + 0.7 * grow
                glow.scale = [s, s, s]
                if var m = base {
                    m.blending = .transparent(opacity: .init(floatLiteral: grow * fade * flicker))
                    glow.model?.materials = [m]
                }
                light.intensity = 9000 * grow * fade * flicker
                root.components.set(light)
                try? await Task.sleep(for: .milliseconds(33))
            }
            root.removeFromParent()
        }
    }

    private func pulse(_ e: Entity, scale: Float) {
        let original = e.transform
        var big = original
        big.scale *= scale
        e.move(to: big, relativeTo: e.parent, duration: 0.25)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.3))
            e.move(to: original, relativeTo: e.parent, duration: 0.25)
        }
    }
}


/// 作るときに見せる面の形の覚え
private struct PlaneShape {
    var extent: SIMD2<Float>
    var center: SIMD3<Float>
    var rotation: Float
    var kind: ARController.AimSurface

    func isClose(to o: PlaneShape) -> Bool {
        kind == o.kind && simd_distance(extent, o.extent) < 0.03 && simd_distance(center, o.center) < 0.02 && abs(rotation - o.rotation) < 0.03
    }
}

// MARK: - カメラ（写真を撮る・そろう絵の破片）

extension ARController {
    /// 撮れるか（追跡が安定しているときだけ。位置と向きが当てにならないと、そろう絵の判定がずれるため）
    var canTakePhoto: Bool { tracking == .normal }

    /// 今の画面の、撮った位置と向き。画面の右・上の向きも含める（縦持ち・横持ちに関わらず、見えている通りにする）
    func currentShot() -> PhotoShot? {
        let b = arView.bounds
        guard b.width > 0, b.height > 0,
              let center = arView.ray(through: CGPoint(x: b.midX, y: b.midY)),
              let top = arView.ray(through: CGPoint(x: b.midX, y: b.minY)) else { return nil }
        let f = simd_normalize(center.direction)
        let t = simd_normalize(top.direction)
        var up = t - f * simd_dot(t, f)
        guard simd_length(up) > 1e-5 else { return nil }
        up = simd_normalize(up)
        let tanHalf = simd_dot(t, up) / max(simd_dot(t, f), 1e-5)
        let right = simd_normalize(simd_cross(f, up))
        let q = simd_quatf(simd_float3x3(columns: (right, up, -f)))
        let pos = arView.cameraTransform.translation
        return PhotoShot(position: [Double(pos.x), Double(pos.y), Double(pos.z)],
                         orientation: [Double(q.imag.x), Double(q.imag.y), Double(q.imag.z), Double(q.real)],
                         fovDeg: Double(2 * atan(tanHalf) * 180 / .pi), aspect: Double(b.width / b.height),
                         phoneHeight: phoneHeight)
    }

    /// AR 画面を画像にする（カメラ映像と仮想の物の両方が入る）
    func snapshot() async -> UIImage? {
        await withCheckedContinuation { cont in
            arView.snapshot(saveToHDR: false) { image in cont.resume(returning: image) }
        }
    }

    /// 今のカメラの位置で、立ててまっすぐ前を向いた行列（そろう絵の視点にする。横に傾けていても絵が立つように）
    func uprightCameraTransform() -> [Double]? {
        guard tracking == .normal, let cam = arView.session.currentFrame?.camera.transform else { return nil }
        let f = simd_normalize(-SIMD3<Float>(cam.columns.2.x, cam.columns.2.y, cam.columns.2.z))
        var right = simd_cross(f, [0, 1, 0])
        right = simd_length(right) > 1e-3 ? simd_normalize(right) : [1, 0, 0]
        let up = simd_cross(right, f)
        var t = simd_float4x4(columns: (SIMD4(right, 0), SIMD4(up, 0), SIMD4(-f, 0), SIMD4(cam.translation, 1)))
        t.columns.3.w = 1
        return t.doubles
    }

    /// そろう絵の視点を置く（作る人）
    func placeViewpoint(id: String, transform: [Double]) {
        guard let t = simd_float4x4(doubles: transform) else { return }
        removeAnchor(id: id)
        let a = ARAnchor(name: "place:\(id)", transform: t)
        arView.session.add(anchor: a)
        let e = AnchorEntity(anchor: a)
        e.name = "place:\(id)"
        arView.scene.addAnchor(e)
        anchorEntities[id] = e
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        redraw()
    }

    /// そろう絵の破片を、置き場所のアンカーの下に出す（作る画面でも遊ぶ画面でも）
    fileprivate func syncAlign() {
        guard let course else { return }
        let arts = Dictionary(uniqueKeysWithValues: course.places.compactMap { p in p.align.map { (p.id, (p, $0)) } })
        for (id, old) in alignEntities where arts[id]?.1 != old.art || old.entity.parent == nil {
            old.entity.removeFromParent()
            alignEntities[id] = nil
        }
        for (id, (place, art)) in arts where alignEntities[id] == nil {
            guard let anchor = anchorEntities[id], let image = AlignArtImage.image(for: art, loader: alignImageLoader)?.cgImage else { continue }
            let root = Entity()
            root.name = "align:\(id)"
            for piece in PhotoMath.pieces(for: place) {
                let uv = piece.uv
                let w = CGFloat(image.width), h = CGFloat(image.height)
                let rect = CGRect(x: uv.u0 * w, y: uv.v0 * h, width: (uv.u1 - uv.u0) * w, height: (uv.v1 - uv.v0) * h).integral
                guard let crop = image.cropping(to: rect),
                      let texture = try? TextureResource.generate(from: crop, options: .init(semantic: .color)) else { continue }
                var material = UnlitMaterial()
                material.color = .init(tint: .white, texture: .init(texture))
                // すき間が見えないよう、少し（★仮 2%）大きく作る
                let mesh = MeshResource.generatePlane(width: Float(piece.width) * 1.02, height: Float(piece.height) * 1.02)
                let e = ModelEntity(mesh: mesh, materials: [material])
                e.position = SIMD3(Float(piece.local[0]), Float(piece.local[1]), Float(piece.local[2]))
                root.addChild(e)
            }
            anchor.addChild(root)
            alignEntities[id] = (root, art)
        }
    }
}

/// そろう絵の元の画像（文字は紙に書いた画像にする）
enum AlignArtImage {
    static func image(for art: AlignArt, loader: ((String) -> UIImage?)?) -> UIImage? {
        if let name = art.image, !name.isEmpty { return loader?(name) }
        guard let text = art.text, !text.isEmpty else { return nil }
        let height: CGFloat = 256
        let size = CGSize(width: height * CGFloat(art.effectiveAspect), height: height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(red: 0.98, green: 0.95, blue: 0.86, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let fontSize = min(height * 0.72, size.width / CGFloat(max(text.count, 1)) * 0.9)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize, weight: .heavy),
                .foregroundColor: UIColor(red: 0.25, green: 0.12, blue: 0.05, alpha: 1),
            ]
            let str = NSAttributedString(string: text, attributes: attrs)
            let b = str.size()
            str.draw(at: CGPoint(x: (size.width - b.width) / 2, y: (size.height - b.height) / 2))
        }
    }
}

// MARK: - 物・視線（M8）

extension ARController {
    /// 物の板をそろえる（見た目が変わった物だけ作り直す）
    fileprivate func syncThings() {
        guard let course else { return }
        let state = renderInput?.state
        var desired: [String: ThingState] = [:]
        for t in course.allThings {
            desired[t.id] = state?.thing(t.id, in: course) ?? ThingState(place: t.place, behavior: t.behavior)
        }
        thingStates = desired
        for (id, old) in thingEntities where desired[id] == nil {
            old.root.removeFromParent()
            thingEntities[id] = nil
        }
        for (id, light) in thingLights where desired[id] == nil {
            light.removeFromParent()
            thingLights[id] = nil
        }
        for t in course.allThings where thingLights[t.id] == nil {
            let light = EntityFactory.light(solved: false)
            light.isEnabled = false
            worldRoot.addChild(light)
            billboards.append(light)
            thingLights[t.id] = light
        }
        for t in course.allThings {
            guard let ts = desired[t.id] else { continue }
            let key = Self.thingKey(t, ts)
            if let old = thingEntities[t.id], old.key == key, old.root.parent != nil { continue }
            thingEntities[t.id]?.root.removeFromParent()
            if t.look.asset == ThingAsset.text3d.rawValue {
                // 3D の文字：板ではなく、立体の文字を置く（吹き出し・札は付けない）
                let text = (t.look.text ?? "").isEmpty ? "もじ" : t.look.text!
                let board = EntityFactory.text3D(text, height: Float(t.effectiveSize))
                board.name = "thing:\(t.id)"
                let root = Entity()
                root.name = "thingRoot:\(t.id)"
                root.addChild(board)
                worldRoot.addChild(root)
                thingEntities[t.id] = (root, board, key, 0)
                continue
            }
            guard let composed = ThingArt.composed(look: t.look, behavior: ts.behavior, loader: alignImageLoader),
                  let cg = composed.image.cgImage,
                  let texture = try? TextureResource.generate(from: cg, options: .init(semantic: .color)) else { continue }
            var material = UnlitMaterial()
            material.color = .init(tint: .white, texture: .init(texture))
            material.blending = .transparent(opacity: .init(floatLiteral: 1))
            let height = Float(t.effectiveSize) / Float(composed.boardFraction)
            let width = height * Float(composed.image.size.width / composed.image.size.height)
            let board = ModelEntity(mesh: .generatePlane(width: width, height: height), materials: [material])
            // 板の中心が、物の位置に来るようにずらす
            let center = (0.5 - Float(composed.boardCenter)) * height
            board.position.y = -center
            board.name = "thing:\(t.id)"
            board.generateCollisionShapes(recursive: false)
            let root = Entity()
            root.name = "thingRoot:\(t.id)"
            root.addChild(board)
            worldRoot.addChild(root)
            thingEntities[t.id] = (root, board, key, center)
        }
        if worldRoot.parent == nil { arView.scene.addAnchor(worldRoot) }
        if thingUpdate == nil {
            thingUpdate = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateThings() }
            }
        }
    }

    static func thingKey(_ t: Thing, _ s: ThingState) -> String {
        let b = s.behavior
        return [t.look.asset ?? "", t.look.image ?? "", t.look.text ?? "", b.speech ?? "", b.holdText ?? "", b.holdItem ?? "",
                String(t.effectiveSize)].joined(separator: "|")
    }

    /// 毎フレーム：位置（動きの計算）・向き・動き方・写り方
    fileprivate func updateThings() {
        guard let course, !thingEntities.isEmpty else { return }
        let now = elapsedProvider?() ?? 0
        let cam = arView.cameraTransform.translation
        for (id, e) in thingEntities {
            guard let ts = thingStates[id] else { continue }
            let vis = ts.behavior.effectiveVisibility
            let shown = ts.capturedIn == nil && (capturing ? vis.inPhoto : (mode == .make ? vis != .hidden : vis.onScreen))
            // 画面には出ない物（写真だけ）は、遊ぶとき、その場所にいつもの光を出す（撮る瞬間は消す）
            if let light = thingLights[id] {
                let lit = mode == .play && !capturing && ts.capturedIn == nil && vis == .photoOnly
                light.isEnabled = lit
                if lit {
                    if ts.behavior.route == nil, let a = anchorEntities[ts.place] {
                        light.position = a.position(relativeTo: nil) + [0, 0.06, 0]
                    } else if let p = ThingMath.position(ts, course: course, at: now) {
                        light.position = SIMD3(Float(p[0]), Float(p[1]) + 0.06, Float(p[2]))
                    }
                }
            }
            var blinkOff = false
            if ts.behavior.effectiveMotion == .blink { blinkOff = Int(now * 2) % 2 == 1 && !capturing }
            e.root.isEnabled = shown && !blinkOff
            guard e.root.isEnabled else { continue }
            var pos: SIMD3<Float>
            if ts.behavior.route == nil, let a = anchorEntities[ts.place] {
                pos = a.position(relativeTo: nil)
            } else if let p = ThingMath.position(ts, course: course, at: now) {
                pos = SIMD3(Float(p[0]), Float(p[1]), Float(p[2]))
            } else {
                continue
            }
            let t = Float(now)
            switch ts.behavior.effectiveMotion {
            case .float: pos.y += 0.04 * sin(t * 2.2)
            default: break
            }
            e.root.position = pos
            // 向く
            var target: SIMD3<Float>?
            switch ts.behavior.effectiveFacing {
            case .player: target = cam
            case .place:
                if let pid = ts.behavior.facingPlace, let a = anchorEntities[pid] { target = a.position(relativeTo: nil) }
            case .fixed: target = nil
            }
            if let target, hypot(target.x - pos.x, target.z - pos.z) > 0.02 {
                // 板の表（+Z）を相手に向ける（立てたまま左右だけ）
                let away = SIMD3<Float>(2 * pos.x - target.x, pos.y, 2 * pos.z - target.z)
                e.root.look(at: away, from: pos, relativeTo: nil)
            } else if ts.behavior.effectiveFacing == .fixed {
                e.root.orientation = (anchorEntities[ts.place]?.orientation(relativeTo: nil)) ?? simd_quatf(angle: 0, axis: [0, 1, 0])
            }
            switch ts.behavior.effectiveMotion {
            case .sway: e.board.orientation = simd_quatf(angle: 0.18 * sin(t * 2.5), axis: [0, 0, 1])
            case .spin: e.board.orientation = simd_quatf(angle: t * 2, axis: [0, 1, 0])
            default: e.board.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
            }
        }
        // そろう絵の破片の写り方
        for (id, a) in alignEntities {
            let vis = a.art.visibility ?? .normal
            a.entity.isEnabled = capturing ? vis.inPhoto : (mode == .make || vis.onScreen)
            _ = id
        }
    }

    /// タップした物の ID（物の板をタップしたとき）
    func thingID(at point: CGPoint) -> String? {
        for e in arView.entities(at: point) {
            var cur: Entity? = e
            while let c = cur {
                if c.name.hasPrefix("thing:") { return String(c.name.dropFirst("thing:".count)) }
                cur = c.parent
            }
        }
        return nil
    }

    // MARK: 視線

    /// 今のスマホの位置と向き（視線の判定に使う。1 秒に ★5 回、遊ぶ画面が送る）
    func currentPose() -> PoseSample? {
        guard tracking == .normal, let s = currentShot() else { return nil }
        return PoseSample(position: s.position, orientation: s.orientation, fovDeg: s.fovDeg, aspect: s.aspect)
    }
}
