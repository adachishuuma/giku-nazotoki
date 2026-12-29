import NazoCore
import RealityKit
import UIKit

/// AR の中に出す形を作る（ar.md：単純な形で十分）。
@MainActor
enum EntityFactory {
    static let blue = UIColor(hex: 0x004E97)
    static let gold = UIColor(hex: 0xF4A900)
    static let glow = UIColor(hex: 0xFFE27A)

    // MARK: 謎のありか

    /// 謎のありかの光の名前。この名前の物は、上から見下ろしてもカメラの方を向ける（ARController）
    static let lightName = "light"

    /// 謎のありか：部屋にまぎれる小さな光。何の謎かはタップするまで分からない（探すわくわくのため）。
    /// 解けていない＝金色にきらきら ／ 解けた＝小さく淡い緑で動かない。大きさは ★仮
    /// uv：ブラックライトで浮かんだ謎。見えないインクのように紫に光る
    static func light(solved: Bool, uv: Bool = false) -> Entity {
        let root = Entity()
        root.name = lightName
        let size: Float = solved ? 0.035 : 0.08
        let glow = ModelEntity(mesh: .generatePlane(width: size, height: size), materials: [lightMaterial(solved: solved, uv: uv && !solved)])
        root.addChild(glow)
        if !solved { twinkle(glow) }
        // 見た目は小さくても、指では押しやすく
        root.components.set(CollisionComponent(shapes: [.generateBox(size: [0.12, 0.12, 0.12])]))
        return root
    }

    /// ゆっくり大きく・小さくをくり返す
    private static func twinkle(_ e: Entity, from scale: Float = 0.6) {
        var small = e.transform
        small.scale = [scale, scale, scale]
        let animation = FromToByAnimation(from: small, to: e.transform, duration: 1.1, timing: .easeInOut,
                                          bindTarget: .transform, repeatMode: .autoReverse, fillMode: .both)
        if let resource = try? AnimationResource.generate(with: animation) {
            e.playAnimation(resource.repeat())
        }
    }

    private static var lightMaterials: [String: UnlitMaterial] = [:]

    private static func lightMaterial(solved: Bool, uv: Bool = false) -> UnlitMaterial {
        let cacheKey = "\(solved)-\(uv)"
        if let m = lightMaterials[cacheKey] { return m }
        let color = solved ? UIColor(hex: 0x1F9A5A) : uv ? uvColor : gold
        var m = UnlitMaterial(color: color)
        if let image = lightImage(color: color, star: !solved).cgImage,
           let texture = try? TextureResource.generate(from: image, options: .init(semantic: .color)) {
            m.color = .init(tint: .white, texture: .init(texture))
            m.blending = .transparent(opacity: .init(floatLiteral: solved ? 0.6 : 1))
        }
        lightMaterials[cacheKey] = m
        return m
    }

    /// 光の絵：外へ向かって消えるにじみと、白い芯。star なら十字のきらめきも足す
    private static func lightImage(color: UIColor, star: Bool) -> UIImage {
        let size: CGFloat = 256, c = size / 2
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: c, y: c)
            func glow(_ colors: [UIColor], _ stops: [CGFloat], radius: CGFloat) {
                guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: stops) else { return }
                cg.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
            }
            glow([color.withAlphaComponent(0.85), color.withAlphaComponent(0.3), color.withAlphaComponent(0)], [0, 0.45, 1], radius: c * 0.8)
            if star {
                let long = c * 0.95, thin = c * 0.09
                let path = UIBezierPath()
                for k in 0..<8 {
                    let a = CGFloat(k) * .pi / 4, r = k % 2 == 0 ? long : thin
                    let p = CGPoint(x: c + cos(a) * r, y: c + sin(a) * r)
                    k == 0 ? path.move(to: p) : path.addLine(to: p)
                }
                path.close()
                Self.glow.setFill()
                path.fill()
            }
            glow([.white, .white, UIColor.white.withAlphaComponent(0)], [0, 0.45, 1], radius: c * 0.24)
        }
    }

    // MARK: ブラックライト

    /// ブラックライトの紫
    static let uvColor = UIColor(hex: 0xB061FF)

    /// ブラックライトで照らした光のたまり。紫のにじみと、ふちの明るい輪。カメラの方を向けて使う
    static func uvGlow() -> ModelEntity {
        var m = UnlitMaterial(color: uvColor)
        if let cg = uvImage.cgImage, let texture = try? TextureResource.generate(from: cg, options: .init(semantic: .color)) {
            m.color = .init(tint: .white, texture: .init(texture))
            m.blending = .transparent(opacity: .init(floatLiteral: 1))
        }
        let e = ModelEntity(mesh: .generatePlane(width: 0.36, height: 0.36), materials: [m])
        e.name = "uvGlow"
        return e
    }

    private static let uvImage: UIImage = {
        let size: CGFloat = 256, c = size / 2
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { ctx in
            let cg = ctx.cgContext
            let center = CGPoint(x: c, y: c)
            let colors = [UIColor(hex: 0xE6CCFF).withAlphaComponent(0.55), uvColor.withAlphaComponent(0.45),
                          UIColor(hex: 0x6A1BFF).withAlphaComponent(0.25), UIColor(hex: 0x6A1BFF).withAlphaComponent(0)]
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: [0, 0.35, 0.75, 1]) {
                cg.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: c, options: [])
            }
            // 光の輪のふち
            cg.setStrokeColor(UIColor(hex: 0xD9B3FF).withAlphaComponent(0.6).cgColor)
            cg.setLineWidth(3)
            cg.strokeEllipse(in: CGRect(x: c * 0.28, y: c * 0.28, width: c * 1.44, height: c * 1.44))
        }
    }()

    // MARK: 時刻で姿が変わる物

    /// 絵文字を板にして置く（立体の文字では、絵文字の色が出ないため）。拾えるアイテムは、右下に小さく出す。大きさは ★仮（18cm）
    static func prop(_ emoji: String, item: String?) -> Entity {
        let root = Entity()
        root.addChild(emojiPlane(emoji, size: 0.18))
        if let item {
            let small = emojiPlane(item, size: 0.08)
            small.position = [0.07, -0.05, 0.01]
            root.addChild(small)
            twinkle(small, from: 0.8)
        }
        root.components.set(CollisionComponent(shapes: [.generateBox(size: [0.18, 0.18, 0.04])]))
        return root
    }

    private static func emojiPlane(_ emoji: String, size: Float) -> ModelEntity {
        var material = UnlitMaterial(color: .white)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let side: CGFloat = 256
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            // 2 文字書いても、板からはみ出さないように縮める
            var font = UIFont.systemFont(ofSize: 200)
            var box = (emoji as NSString).size(withAttributes: [.font: font])
            let fit = min(1, (side - 8) / max(box.width, box.height, 1))
            font = font.withSize(200 * fit)
            box = (emoji as NSString).size(withAttributes: [.font: font])
            (emoji as NSString).draw(at: CGPoint(x: (side - box.width) / 2, y: (side - box.height) / 2), withAttributes: [.font: font])
        }
        if let cg = image.cgImage, let texture = try? TextureResource.generate(from: cg, options: .init(semantic: .color)) {
            material.color = .init(tint: .white, texture: .init(texture))
            material.blending = .transparent(opacity: .init(floatLiteral: 1))
        }
        return ModelEntity(mesh: .generatePlane(width: size, height: size), materials: [material])
    }

    // MARK: 仕掛けの場所の吹き出し

    /// 仕掛けの場所の小さな吹き出し（中は「…」だけ）。何をするかは書かない。大きさは ★仮（横 6cm）
    static func bubble() -> Entity {
        let root = Entity()
        var material = UnlitMaterial(color: .white)
        if let cg = bubbleImage.cgImage, let texture = try? TextureResource.generate(from: cg, options: .init(semantic: .color)) {
            material.color = .init(tint: .white, texture: .init(texture))
            material.blending = .transparent(opacity: .init(floatLiteral: 1))
        }
        let sign = ModelEntity(mesh: .generatePlane(width: 0.06, height: 0.06), materials: [material])
        root.addChild(sign)
        twinkle(sign, from: 0.85)
        // 見た目は小さくても、指では押しやすく
        root.components.set(CollisionComponent(shapes: [.generateBox(size: [0.12, 0.12, 0.04])]))
        return root
    }

    static let bubbleImage: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: format).image { _ in
            let ink = UIColor(hex: 0x4A3115)
            let shape = UIBezierPath(roundedRect: CGRect(x: 16, y: 24, width: 224, height: 156), cornerRadius: 70)
            let tail = UIBezierPath()
            tail.move(to: CGPoint(x: 100, y: 170))
            tail.addLine(to: CGPoint(x: 128, y: 236))
            tail.addLine(to: CGPoint(x: 156, y: 170))
            ink.setStroke()
            for path in [shape, tail] { path.lineWidth = 12; path.lineJoinStyle = .round; path.stroke() }
            UIColor(hex: 0xFFF8E1).setFill()
            shape.fill()
            tail.fill()
            ink.setFill()
            for x in [78, 128, 178] { UIBezierPath(ovalIn: CGRect(x: x - 14, y: 88, width: 28, height: 28)).fill() }
        }
    }()

    // MARK: 形

    /// 宝箱のふたが開いた向き
    static let lidOpen = simd_quatf(angle: -.pi * 0.6, axis: [1, 0, 0])

    /// アプリが用意した形（箱・封筒・鍵・カード・宝箱）
    static func model(_ name: String, open: Bool = false) -> Entity {
        let root = Entity()
        switch name {
        case "chest":
            let base = ModelEntity(mesh: .generateBox(width: 0.3, height: 0.16, depth: 0.2, cornerRadius: 0.01),
                                   materials: [SimpleMaterial(color: UIColor(hex: 0x8B5A2B), isMetallic: false)])
            base.position.y = 0.08
            let lidPivot = Entity()
            lidPivot.name = "lid"
            lidPivot.position = [0, 0.16, -0.1]
            if open { lidPivot.orientation = lidOpen }
            let lid = ModelEntity(mesh: .generateBox(width: 0.31, height: 0.05, depth: 0.21, cornerRadius: 0.01),
                                  materials: [SimpleMaterial(color: UIColor(hex: 0xA0522D), isMetallic: false)])
            lid.position = [0, 0.025, 0.105]
            lidPivot.addChild(lid)
            let lock = ModelEntity(mesh: .generateBox(size: 0.04), materials: [SimpleMaterial(color: gold, isMetallic: true)])
            lock.position = [0, 0.13, 0.105]
            root.addChild(base)
            root.addChild(lidPivot)
            root.addChild(lock)
        case "dusty":
            // 金の台にのった赤い宝石。みがくまで、灰色のほこり（dust）に包まれている
            let stand = ModelEntity(mesh: .generateBox(width: 0.08, height: 0.02, depth: 0.08, cornerRadius: 0.01),
                                    materials: [SimpleMaterial(color: gold, isMetallic: true)])
            stand.position.y = 0.01
            let gem = ModelEntity(mesh: .generateBox(size: 0.045), materials: [SimpleMaterial(color: UIColor(hex: 0xC0162F), roughness: 0.1, isMetallic: true)])
            gem.position.y = 0.055
            gem.orientation = simd_quatf(angle: .pi / 4, axis: simd_normalize([1, 0, 1]))
            root.addChild(stand)
            root.addChild(gem)
            if !open {
                let dust = Entity()
                dust.name = "dust"
                for (p, size) in [(SIMD3<Float>(0, 0.045, 0), Float(0.05)), ([0.035, 0.02, 0.02], 0.028), ([-0.03, 0.025, 0.025], 0.03), ([0.01, 0.02, -0.035], 0.03)] {
                    let puff = ModelEntity(mesh: .generateSphere(radius: size), materials: [SimpleMaterial(color: UIColor(hex: 0x8D867B), roughness: 1, isMetallic: false)])
                    puff.position = p
                    dust.addChild(puff)
                }
                root.addChild(dust)
            }
        case "switch":
            root.addChild(ModelEntity(mesh: .generateBox(width: 0.07, height: 0.11, depth: 0.01, cornerRadius: 0.005),
                                      materials: [SimpleMaterial(color: UIColor(hex: 0xEDE7DA), isMetallic: false)]))
            let button = ModelEntity(mesh: .generateBox(width: 0.035, height: 0.06, depth: 0.012, cornerRadius: 0.004), materials: [])
            button.name = "lamp"
            button.position.z = 0.006
            button.model?.materials = [lampMaterial(on: open)]
            root.addChild(button)
        case "ice":
            // 氷：すきとおった青い四角の中に、紙がうっすら見える。とけたら水たまりと紙が残る
            let paper = ModelEntity(mesh: .generateBox(width: 0.05, height: 0.065, depth: 0.003), materials: [UnlitMaterial(color: UIColor(hex: 0xF3E2B8))])
            paper.position.y = 0.045
            root.addChild(paper)
            let puddle = ModelEntity(mesh: .generatePlane(width: 0.17, depth: 0.13, cornerRadius: 0.06), materials: [clear(0x6EC6F5, 0.55)])
            puddle.position.y = 0.002
            root.addChild(puddle)
            if !open {
                let ice = ModelEntity(mesh: .generateBox(size: 0.11, cornerRadius: 0.012), materials: [clear(0xBFE8FF, 0.6)])
                ice.position.y = 0.057
                root.addChild(ice)
            }
        case "sundial":
            // 日時計：石の台に、棒と、台の上にのびる影と、めあての星
            let stone = ModelEntity(mesh: .generateBox(width: 0.18, height: 0.015, depth: 0.18, cornerRadius: 0.007), materials: [SimpleMaterial(color: UIColor(hex: 0xD8CDB8), roughness: 1, isMetallic: false)])
            stone.position.y = 0.0075
            root.addChild(stone)
            let pole = ModelEntity(mesh: .generateBox(width: 0.01, height: 0.09, depth: 0.01, cornerRadius: 0.004), materials: [SimpleMaterial(color: UIColor(hex: 0xB8860B), isMetallic: true)])
            pole.position.y = 0.06
            root.addChild(pole)
            let pivot = Entity()
            pivot.position.y = 0.0165
            pivot.orientation = simd_quatf(angle: open ? -0.7 : 0.7, axis: [0, 1, 0])
            let shadow = ModelEntity(mesh: .generatePlane(width: 0.014, depth: 0.07, cornerRadius: 0.005), materials: [clear(0x000000, 0.55)])
            shadow.position.z = 0.04
            pivot.addChild(shadow)
            root.addChild(pivot)
            let star = ModelEntity(mesh: .generateSphere(radius: 0.007), materials: [UnlitMaterial(color: UIColor(hex: 0xA32A1C))])
            star.position = [-0.052, 0.018, 0.062]
            root.addChild(star)
        case "calendar":
            // 日めくり：白い紙の上に赤い帯と、日付の数字
            let sheet = ModelEntity(mesh: .generateBox(width: 0.12, height: 0.14, depth: 0.006, cornerRadius: 0.003), materials: [UnlitMaterial(color: .white)])
            let band = ModelEntity(mesh: .generateBox(width: 0.12, height: 0.034, depth: 0.008, cornerRadius: 0.003), materials: [UnlitMaterial(color: UIColor(hex: 0xA32A1C))])
            band.position.y = 0.053
            let day = text(open ? "2" : "1", size: 0.07, color: UIColor(hex: 0x4A3115))
            day.position = [0, -0.015, 0.004]
            for e in [sheet, band, day] { root.addChild(e) }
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
        case "memo":
            // メモ：少し傾いた紙に、線と赤いピン。立てて置き、遠くからでも紙と分かるように
            let paper = Entity()
            paper.orientation = simd_quatf(angle: 0.12, axis: [0, 0, 1])
            paper.position.y = 0.075
            paper.addChild(ModelEntity(mesh: .generateBox(width: 0.11, height: 0.14, depth: 0.003, cornerRadius: 0.004),
                                       materials: [SimpleMaterial(color: UIColor(hex: 0xFFF8E1), isMetallic: false)]))
            for k in 0..<5 {
                let line = ModelEntity(mesh: .generateBox(width: 0.08, height: 0.003, depth: 0.001),
                                       materials: [UnlitMaterial(color: UIColor(hex: 0x6B8EC9))])
                line.position = [0, 0.04 - Float(k) * 0.02, 0.002]
                paper.addChild(line)
            }
            let pin = ModelEntity(mesh: .generateSphere(radius: 0.008), materials: [SimpleMaterial(color: .red, isMetallic: false)])
            pin.position = [0, 0.06, 0.004]
            paper.addChild(pin)
            root.addChild(paper)
        case "card":
            root.addChild(ModelEntity(mesh: .generateBox(width: 0.09, height: 0.12, depth: 0.004, cornerRadius: 0.008),
                                      materials: [SimpleMaterial(color: glow, isMetallic: false)]))
        default:
            root.addChild(ModelEntity(mesh: .generateBox(width: 0.15, height: 0.15, depth: 0.15, cornerRadius: 0.01),
                                      materials: [SimpleMaterial(color: UIColor(hex: 0xC8A165), isMetallic: false)]))
        }
        return root
    }

    /// すきとおった色
    private static func clear(_ hex: UInt32, _ alpha: Float) -> UnlitMaterial {
        var m = UnlitMaterial(color: UIColor(hex: hex))
        m.blending = .transparent(opacity: .init(floatLiteral: alpha))
        return m
    }

    /// 当たり判定を見た目の大きさに合わせる。大きすぎると、近くに置いた別の謎をふさいでしまう。
    /// 指で押しやすいよう、小さい物でも 10cm は取る（★仮）。先に決めてある物（光・吹き出しなど）はそのまま
    static func fitCollision(_ e: Entity) {
        guard e.components[CollisionComponent.self] == nil else { return }
        let b = e.visualBounds(recursive: true, relativeTo: e)
        guard !b.isEmpty else { return }
        let shape = ShapeResource.generateBox(size: simd_max(b.extents, SIMD3(repeating: 0.1))).offsetBy(translation: b.center)
        e.components.set(CollisionComponent(shapes: [shape]))
    }

    /// スイッチのボタン：消えているときは、暗い所でも見つかるくらいのオレンジ
    static func lampMaterial(on: Bool) -> UnlitMaterial { UnlitMaterial(color: on ? glow : UIColor(hex: 0xC65A00)) }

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

    /// 立体の文字（物の「3D の文字」）。height は文字の高さ（m）。奥行きのある金色の文字
    static func text3D(_ string: String, height: Float) -> ModelEntity {
        let font = UIFont.systemFont(ofSize: CGFloat(height), weight: .heavy)
        let mesh = MeshResource.generateText(string, extrusionDepth: height * 0.25, font: font,
                                             containerFrame: .zero, alignment: .center, lineBreakMode: .byClipping)
        let material = SimpleMaterial(color: UIColor(red: 1, green: 0.78, blue: 0.2, alpha: 1), roughness: 0.25, isMetallic: true)
        let e = ModelEntity(mesh: mesh, materials: [material])
        let b = mesh.bounds
        e.position = [-(b.min.x + b.max.x) / 2, -(b.min.y + b.max.y) / 2, -(b.min.z + b.max.z) / 2]
        let wrapper = ModelEntity()
        wrapper.addChild(e)
        wrapper.generateCollisionShapes(recursive: true)
        return wrapper
    }

    /// 空間の文字（plain は黒の半透明の背景に白）
    static func spaceText(_ string: String, style: TextStyle, alpha: Double = 1) -> Entity {
        switch style {
        case .glow:
            return text(string, size: 0.08, color: glow, alpha: alpha)
        case .solid3d:
            let t = text3D(string, height: 0.1)
            if alpha < 1 {
                t.children.compactMap { $0 as? ModelEntity }.forEach { m in
                    m.model?.materials = m.model?.materials.map { _ in
                        var u = UnlitMaterial(color: UIColor(red: 1, green: 0.78, blue: 0.2, alpha: 1))
                        u.blending = .transparent(opacity: .init(floatLiteral: Float(max(alpha, 0.02))))
                        return u
                    } ?? []
                }
            }
            return t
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
