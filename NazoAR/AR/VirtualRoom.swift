import RealityKit
import UIKit

/// 遊び方の練習で使う「仮想の部屋」（カメラを使わず、RealityKit の箱で描く部屋）。
/// 位置は m。部屋のまん中の床が原点で、奥の壁が -z。練習のコース（Course.playTutorial）の置き場所は、この部屋の家具に合わせてある：
/// 本棚の上（-0.75, 1.85, -1.75）・机の上（0, 0.8, -1.55）・壁の額（0.75, 1.85, -1.98）。
@MainActor
enum VirtualRoom {
    /// 目の位置（入口の近く）。ここから奥を見ると、3 つの光が V の形に並ぶ
    static let eye = SIMD3<Float>(0, 1.3, 0.4)
    /// 見える広さ（縦の角度）。縦長の画面で、奥の 3 つの光が一度に入るように広めにする
    static let fieldOfView: Float = 88
    /// 置き場所に出す物（謎の光など）の大きさの倍率。AR より遠くから見るので大きくする
    static let markScale: Float = 3
    static let background = UIColor(red: 0.35, green: 0.4, blue: 0.46, alpha: 1)

    static func make() -> Entity {
        let root = Entity()
        root.name = "virtualRoom"
        let wall = UIColor(red: 0.62, green: 0.68, blue: 0.74, alpha: 1)
        let side = UIColor(red: 0.56, green: 0.62, blue: 0.68, alpha: 1)
        let wood = UIColor(red: 0.62, green: 0.45, blue: 0.30, alpha: 1)
        let dark = UIColor(red: 0.40, green: 0.28, blue: 0.19, alpha: 1)

        func box(_ size: SIMD3<Float>, _ color: UIColor, _ p: SIMD3<Float>, radius: Float = 0.005) {
            let m = SimpleMaterial(color: color, roughness: 0.9, isMetallic: false)
            let e = ModelEntity(mesh: .generateBox(size: size, cornerRadius: min(radius, size.min() / 2)), materials: [m])
            e.position = p
            root.addChild(e)
        }

        // 床・壁・天井（幅 4m・奥行 4.2m・高さ 2.6m）
        box([4, 0.02, 4.2], UIColor(red: 0.72, green: 0.55, blue: 0.38, alpha: 1), [0, -0.01, 0], radius: 0)
        box([4, 2.6, 0.05], wall, [0, 1.3, -2.1], radius: 0)
        box([4, 2.6, 0.05], wall, [0, 1.3, 2.1], radius: 0)
        box([0.05, 2.6, 4.2], side, [-2, 1.3, 0], radius: 0)
        box([0.05, 2.6, 4.2], side, [2, 1.3, 0], radius: 0)
        box([4, 0.02, 4.2], .white, [0, 2.6, 0], radius: 0)
        box([4, 0.08, 0.02], .white, [0, 0.04, -2.07], radius: 0)
        // ラグ
        box([1.8, 0.01, 1.3], UIColor(red: 0.55, green: 0.66, blue: 0.62, alpha: 1), [0, 0.005, -0.3], radius: 0)

        // 本棚（奥の左）。上に 1 つめの光
        box([0.8, 1.8, 0.3], dark, [-0.75, 0.9, -1.95])
        let colors: [UIColor] = [.systemBlue, .systemRed, .systemGreen, .systemOrange, .systemPurple]
        for (i, y) in [Float(0.4), 0.85, 1.3].enumerated() {
            box([0.72, 0.03, 0.26], wood, [-0.75, y, -1.79])
            for j in 0..<5 {
                box([0.1, 0.3, 0.2], colors[(i + j) % 5], [-1.03 + Float(j) * 0.14, y + 0.17, -1.82])
            }
        }
        // 机（奥のまん中）といす。上に 2 つめの光
        box([1.0, 0.05, 0.55], wood, [0, 0.72, -1.6])
        for x: Float in [-0.45, 0.45] { for z: Float in [-1.83, -1.37] { box([0.05, 0.7, 0.05], dark, [x, 0.35, z]) } }
        box([0.42, 0.05, 0.42], dark, [0, 0.45, -1.05])
        box([0.42, 0.5, 0.05], dark, [0, 0.72, -0.85])
        box([0.24, 0.05, 0.17], UIColor(red: 0.75, green: 0.25, blue: 0.22, alpha: 1), [-0.3, 0.77, -1.7])
        // 壁の額（奥の右）。前に 3 つめの光
        box([0.5, 0.4, 0.03], dark, [0.75, 1.85, -2.06])
        box([0.42, 0.32, 0.02], UIColor(red: 0.95, green: 0.93, blue: 0.85, alpha: 1), [0.75, 1.85, -2.045])
        // 右の壁の窓
        box([0.02, 1.0, 1.3], UIColor(red: 0.62, green: 0.80, blue: 0.95, alpha: 1), [1.97, 1.5, -0.3], radius: 0)
        // ソファ（左の手前）と植木（右の奥）
        box([0.8, 0.4, 1.5], UIColor(red: 0.30, green: 0.42, blue: 0.62, alpha: 1), [-1.55, 0.2, 0.4], radius: 0.05)
        box([0.2, 0.55, 1.5], UIColor(red: 0.26, green: 0.37, blue: 0.56, alpha: 1), [-1.88, 0.55, 0.4], radius: 0.05)
        box([0.3, 0.35, 0.3], UIColor(red: 0.85, green: 0.55, blue: 0.35, alpha: 1), [1.6, 0.17, -1.8])
        let leaves = ModelEntity(mesh: .generateSphere(radius: 0.3),
                                 materials: [SimpleMaterial(color: UIColor(red: 0.25, green: 0.55, blue: 0.3, alpha: 1), roughness: 0.9, isMetallic: false)])
        leaves.position = [1.6, 0.65, -1.8]
        root.addChild(leaves)
        // 入口のドア（手前の壁）
        box([0.9, 2.0, 0.04], wood, [0.9, 1.0, 2.07])

        // あかり
        let sun = DirectionalLight()
        sun.light.intensity = 2600
        sun.look(at: [0, 0, -1], from: [1.5, 3, 2], relativeTo: nil)
        root.addChild(sun)
        let lamp = PointLight()
        lamp.light.intensity = 26000
        lamp.light.attenuationRadius = 8
        lamp.position = [0, 2.3, -0.4]
        root.addChild(lamp)
        return root
    }
}
