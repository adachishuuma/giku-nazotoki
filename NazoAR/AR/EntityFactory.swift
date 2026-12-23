import NazoCore
import RealityKit
import UIKit

/// AR の中に出す形を作る（ar.md：単純な形で十分）。
@MainActor
enum EntityFactory {
    static let blue = UIColor(hex: 0x004E97)
    static let gold = UIColor(hex: 0xF4A900)
    static let glow = UIColor(hex: 0xFFE27A)

    // MARK: 謎カード

    /// 解けていない＝青く光る ／ 解けた＝灰色で小さく
    static func card(title: String, solved: Bool) -> Entity {
        let root = Entity()
        let color = solved ? UIColor.gray : blue
        let board = ModelEntity(
            mesh: .generateBox(width: 0.16, height: 0.11, depth: 0.006, cornerRadius: 0.012),
            materials: [UnlitMaterial(color: color)]
        )
        root.addChild(board)
        let mark = text(solved ? "✓" : "?", size: 0.05, color: solved ? .white : glow)
        mark.position = [0, 0.008, 0.004]
        root.addChild(mark)
        let label = text(title, size: 0.018, color: .white)
        label.position = [0, -0.038, 0.004]
        root.addChild(label)
        if solved { root.scale = [0.6, 0.6, 0.6] }
        root.components.set(CollisionComponent(shapes: [.generateBox(width: 0.18, height: 0.13, depth: 0.03)]))
        return root
    }

    // MARK: 形

    /// アプリが用意した形（箱・封筒・鍵・カード・宝箱）
    static func model(_ name: String) -> Entity {
        let root = Entity()
        switch name {
        case "chest":
            let base = ModelEntity(mesh: .generateBox(width: 0.3, height: 0.16, depth: 0.2, cornerRadius: 0.01),
                                   materials: [SimpleMaterial(color: UIColor(hex: 0x8B5A2B), isMetallic: false)])
            base.position.y = 0.08
            let lidPivot = Entity()
            lidPivot.name = "lid"
            lidPivot.position = [0, 0.16, -0.1]
            let lid = ModelEntity(mesh: .generateBox(width: 0.31, height: 0.05, depth: 0.21, cornerRadius: 0.01),
                                  materials: [SimpleMaterial(color: UIColor(hex: 0xA0522D), isMetallic: false)])
            lid.position = [0, 0.025, 0.105]
            lidPivot.addChild(lid)
            let lock = ModelEntity(mesh: .generateBox(size: 0.04), materials: [SimpleMaterial(color: gold, isMetallic: true)])
            lock.position = [0, 0.13, 0.105]
            root.addChild(base)
            root.addChild(lidPivot)
            root.addChild(lock)
        case "key":
            let ring = ModelEntity(mesh: .generateSphere(radius: 0.025), materials: [SimpleMaterial(color: gold, isMetallic: true)])
            let shaft = ModelEntity(mesh: .generateBox(width: 0.09, height: 0.012, depth: 0.012), materials: [SimpleMaterial(color: gold, isMetallic: true)])
            shaft.position.x = 0.06
            let tooth = ModelEntity(mesh: .generateBox(width: 0.012, height: 0.025, depth: 0.012), materials: [SimpleMaterial(color: gold, isMetallic: true)])
            tooth.position = [0.095, -0.015, 0]
            root.addChild(ring)
            root.addChild(shaft)
            root.addChild(tooth)
        case "envelope":
            root.addChild(ModelEntity(mesh: .generateBox(width: 0.16, height: 0.1, depth: 0.008),
                                      materials: [SimpleMaterial(color: .white, isMetallic: false)]))
            let seal = ModelEntity(mesh: .generateSphere(radius: 0.012), materials: [SimpleMaterial(color: .red, isMetallic: false)])
            seal.position.z = 0.006
            root.addChild(seal)
        case "card":
            root.addChild(ModelEntity(mesh: .generateBox(width: 0.09, height: 0.12, depth: 0.004, cornerRadius: 0.008),
                                      materials: [SimpleMaterial(color: glow, isMetallic: false)]))
        default:
            root.addChild(ModelEntity(mesh: .generateBox(width: 0.15, height: 0.15, depth: 0.15, cornerRadius: 0.01),
                                      materials: [SimpleMaterial(color: UIColor(hex: 0xC8A165), isMetallic: false)]))
        }
        root.components.set(CollisionComponent(shapes: [.generateBox(size: [0.3, 0.25, 0.25])]))
        return root
    }

    /// アイテムを形にする（アイテムの model がなければアイコンの文字）
    static func item(_ def: ItemDef?) -> Entity {
        if let m = def?.model { return model(m) }
        let e = text(def?.icon ?? "📦", size: 0.08, color: .white)
        e.components.set(CollisionComponent(shapes: [.generateBox(size: [0.12, 0.12, 0.12])]))
        return e
    }

    // MARK: 文字

    static func text(_ string: String, size: CGFloat, color: UIColor, alpha: Double = 1, handwritten: Bool = false) -> ModelEntity {
        let font = (handwritten ? UIFont(name: "HiraMaruProN-W4", size: size) : nil) ?? UIFont.systemFont(ofSize: size, weight: .bold)
        let mesh = MeshResource.generateText(string, extrusionDepth: Float(size) * 0.05, font: font,
                                             containerFrame: .zero, alignment: .center, lineBreakMode: .byWordWrapping)
        var material = UnlitMaterial(color: color)
        if alpha < 1 {
            material.blending = .transparent(opacity: .init(floatLiteral: Float(max(alpha, 0.02))))
        }
        let e = ModelEntity(mesh: mesh, materials: [material])
        // 真ん中に寄せる
        let b = mesh.bounds
        e.position = [-(b.min.x + b.max.x) / 2, -(b.min.y + b.max.y) / 2, 0]
        let wrapper = ModelEntity()
        wrapper.addChild(e)
        return wrapper
    }

    /// 空間の文字（plain は黒の半透明の背景に白）
    static func spaceText(_ string: String, style: TextStyle, alpha: Double = 1) -> Entity {
        switch style {
        case .glow:
            return text(string, size: 0.08, color: glow, alpha: alpha)
        case .handwritten:
            return text(string, size: 0.07, color: .white, alpha: alpha, handwritten: true)
        case .plain:
            let root = Entity()
            let t = text(string, size: 0.06, color: .white, alpha: alpha)
            t.position.z = 0.003
            let back = ModelEntity(mesh: .generatePlane(width: Float(string.count) * 0.065 + 0.04, height: 0.1, cornerRadius: 0.02),
                                   materials: [{ var m = UnlitMaterial(color: .black); m.blending = .transparent(opacity: .init(floatLiteral: 0.6 * Float(alpha))); return m }()])
            root.addChild(back)
            root.addChild(t)
            return root
        }
    }

    // MARK: 線

    /// 2 点を結ぶ光る線（太さ 1.5cm）
    static func line(from a: SIMD3<Float>, to b: SIMD3<Float>) -> Entity {
        let length = simd_distance(a, b)
        let e = ModelEntity(mesh: .generateBox(width: 0.015, height: 0.015, depth: max(length, 0.001)),
                            materials: [UnlitMaterial(color: glow)])
        e.position = (a + b) / 2
        if length > 0.001 {
            e.look(at: b, from: e.position, relativeTo: nil)
        }
        return e
    }

    static func corner() -> Entity {
        ModelEntity(mesh: .generateSphere(radius: 0.03), materials: [UnlitMaterial(color: .white)])
    }

    // MARK: 作るときの目印

    /// 置く前の目印：半透明の輪と点（ここに置かれる）
    static func placementPreview() -> Entity {
        let root = Entity()
        var ringMat = UnlitMaterial(color: gold)
        ringMat.blending = .transparent(opacity: .init(floatLiteral: 0.55))
        let ring = ModelEntity(mesh: .generatePlane(width: 0.12, depth: 0.12, cornerRadius: 0.06), materials: [ringMat])
        root.addChild(ring)
        let dot = ModelEntity(mesh: .generateSphere(radius: 0.015), materials: [UnlitMaterial(color: gold)])
        dot.position.y = 0.01
        root.addChild(dot)
        return root
    }

    static func marker(label: String, selected: Bool) -> Entity {
        let root = Entity()
        let ball = ModelEntity(mesh: .generateSphere(radius: 0.03), materials: [UnlitMaterial(color: selected ? gold : blue)])
        root.addChild(ball)
        let t = text(label, size: 0.03, color: .white)
        t.position.y = 0.06
        root.addChild(t)
        root.components.set(CollisionComponent(shapes: [.generateSphere(radius: 0.06)]))
        return root
    }
}

// MARK: - 行列

extension simd_float4x4 {
    /// 列優先の数 16 個から
    init?(doubles d: [Double]) {
        guard d.count == 16 else { return nil }
        let f = d.map(Float.init)
        self.init(columns: (
            SIMD4(f[0], f[1], f[2], f[3]), SIMD4(f[4], f[5], f[6], f[7]),
            SIMD4(f[8], f[9], f[10], f[11]), SIMD4(f[12], f[13], f[14], f[15])
        ))
    }

    /// 列優先の数 16 個に
    var doubles: [Double] {
        [columns.0, columns.1, columns.2, columns.3].flatMap { [Double($0.x), Double($0.y), Double($0.z), Double($0.w)] }
    }

    var translation: SIMD3<Float> { SIMD3(columns.3.x, columns.3.y, columns.3.z) }
}
