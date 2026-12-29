import NazoCore
import UIKit

/// 物の板の絵（素材・作る人の絵・文字を 1 枚の画像にする）。吹き出しと持たせた札も上下に描き足す。
/// 素材の絵は、外部の画像を入れずに絵文字で描く（★仮：あとで絵に差し替えられる）。
enum ThingArt {
    static func emoji(_ a: ThingAsset) -> String {
        switch a {
        case .ghost: "👻"
        case .cat: "🐈"
        case .butterfly: "🦋"
        case .doll: "🪆"
        case .arrow: "➡️"
        case .star: "⭐️"
        case .envelope: "✉️"
        case .key: "🔑"
        case .box: "📦"
        case .chest: "🧰"
        case .text3d: "🔠"
        }
    }

    /// 板の部分の高さ（ピクセル）。板の大きさ（m）はこの高さに当てる
    static let boardPixels: CGFloat = 256

    /// 板の絵。speech・holdText を含めると上下に伸びる。返す boardFraction は「全体の高さのうち板の割合」と板の中心の位置
    static func image(for look: ThingLook, behavior: ThingBehavior, loader: ((String) -> UIImage?)?,
                      includeExtras: Bool = true) -> UIImage? {
        composed(look: look, behavior: behavior, loader: loader, includeExtras: includeExtras)?.image
    }

    struct Composed {
        var image: UIImage
        /// 板の高さ ÷ 全体の高さ
        var boardFraction: CGFloat
        /// 板の中心の、上からの位置（全体の高さに対する割合）
        var boardCenter: CGFloat
    }

    static func composed(look: ThingLook, behavior: ThingBehavior, loader: ((String) -> UIImage?)?,
                         includeExtras: Bool = true) -> Composed? {
        let board = boardImage(look, loader: loader)
        guard let board else { return nil }
        let speech = includeExtras ? behavior.speech : nil
        let tag = includeExtras ? behavior.holdText : nil
        let held = includeExtras ? behavior.holdItem : nil
        let b = boardPixels
        let boardW = max(b * 0.6, b * board.size.width / max(board.size.height, 1))
        let bubbleH: CGFloat = speech == nil ? 0 : 110
        let tagH: CGFloat = (tag == nil && held == nil) ? 0 : 72
        let width = max(boardW, speech.map { min(CGFloat($0.count) * 40 + 60, 900) } ?? 0, tag.map { CGFloat($0.count) * 30 + 40 } ?? 0)
        let size = CGSize(width: width, height: bubbleH + b + tagH)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let img = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            if let speech {
                let rect = CGRect(x: 8, y: 6, width: size.width - 16, height: bubbleH - 30)
                let path = UIBezierPath(roundedRect: rect, cornerRadius: 26)
                path.move(to: CGPoint(x: size.width / 2 - 14, y: rect.maxY))
                path.addLine(to: CGPoint(x: size.width / 2, y: rect.maxY + 22))
                path.addLine(to: CGPoint(x: size.width / 2 + 14, y: rect.maxY))
                UIColor.white.setFill()
                path.fill()
                UIColor.black.withAlphaComponent(0.6).setStroke()
                path.lineWidth = 3
                path.stroke()
                draw(speech, in: rect.insetBy(dx: 12, dy: 6), size: 40, color: .black)
            }
            board.draw(in: CGRect(x: (size.width - boardW) / 2, y: bubbleH, width: boardW, height: b))
            if tag != nil || held != nil {
                let text = [held.map { _ in "🎁" }, tag].compactMap { $0 }.joined(separator: " ")
                let rect = CGRect(x: (size.width - min(size.width, CGFloat(text.count) * 30 + 40)) / 2, y: bubbleH + b + 6,
                                  width: min(size.width, CGFloat(text.count) * 30 + 40), height: tagH - 12)
                UIColor(red: 0.98, green: 0.92, blue: 0.7, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect, cornerRadius: 10).fill()
                draw(text, in: rect.insetBy(dx: 6, dy: 4), size: 28, color: UIColor(red: 0.3, green: 0.15, blue: 0.05, alpha: 1))
            }
        }
        return Composed(image: img, boardFraction: b / size.height, boardCenter: (bubbleH + b / 2) / size.height)
    }

    /// 板だけ（素材・絵の上に文字を重ねる。文字だけなら紙の板）
    static func boardImage(_ look: ThingLook, loader: ((String) -> UIImage?)?) -> UIImage? {
        // 3D の文字：写真には、金色の立体風の文字（紙の板なし）で描く
        if look.asset == ThingAsset.text3d.rawValue {
            let text = (look.text ?? "").isEmpty ? "もじ" : look.text!
            let h = boardPixels
            let w = max(h, CGFloat(text.count) * h * 0.95 + 20)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false
            return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { _ in
                let font = UIFont.systemFont(ofSize: h * 0.82, weight: .heavy)
                let shadow = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor(red: 0.45, green: 0.28, blue: 0.02, alpha: 1)])
                let front = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor(red: 1, green: 0.82, blue: 0.25, alpha: 1),
                                                                          .strokeColor: UIColor(red: 0.6, green: 0.38, blue: 0.0, alpha: 1), .strokeWidth: -3])
                let b = front.size()
                let o = CGPoint(x: (w - b.width) / 2, y: (h - b.height) / 2)
                // 奥行きに見えるよう、少しずらして何枚か重ねる
                for i in stride(from: 10, through: 1, by: -1) {
                    shadow.draw(at: CGPoint(x: o.x + CGFloat(i), y: o.y + CGFloat(i)))
                }
                front.draw(at: o)
            }
        }
        let base: UIImage? = {
            if let name = look.image, !name.isEmpty, let img = loader?(name) { return img }
            if let a = look.asset.flatMap(ThingAsset.init(rawValue:)) { return emojiImage(emoji(a)) }
            return nil
        }()
        let text = look.text.flatMap { $0.isEmpty ? nil : $0 }
        if base == nil && text == nil { return nil }
        let h = boardPixels
        let w: CGFloat = base.map { max(h * 0.6, h * $0.size.width / max($0.size.height, 1)) } ?? max(h, CGFloat(text?.count ?? 1) * h * 0.55 + 40)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { _ in
            if let base {
                base.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
                if let text {
                    let r = CGRect(x: 0, y: h * 0.62, width: w, height: h * 0.34)
                    UIColor.white.withAlphaComponent(0.85).setFill()
                    UIBezierPath(roundedRect: r.insetBy(dx: 10, dy: 0), cornerRadius: 12).fill()
                    draw(text, in: r, size: h * 0.22, color: .black)
                }
            } else if let text {
                let r = CGRect(x: 0, y: 0, width: w, height: h)
                UIColor(red: 0.98, green: 0.95, blue: 0.86, alpha: 1).setFill()
                UIBezierPath(roundedRect: r, cornerRadius: 18).fill()
                draw(text, in: r, size: h * 0.5, color: UIColor(red: 0.25, green: 0.12, blue: 0.05, alpha: 1))
            }
        }
    }

    static func emojiImage(_ s: String) -> UIImage {
        let h = boardPixels
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: h, height: h), format: format).image { _ in
            let str = NSAttributedString(string: s, attributes: [.font: UIFont.systemFont(ofSize: h * 0.8)])
            let b = str.size()
            str.draw(at: CGPoint(x: (h - b.width) / 2, y: (h - b.height) / 2))
        }
    }

    private static func draw(_ text: String, in rect: CGRect, size: CGFloat, color: UIColor) {
        var fontSize = size
        var attrs: [NSAttributedString.Key: Any] = [:]
        var str = NSAttributedString(string: text)
        repeat {
            attrs = [.font: UIFont.systemFont(ofSize: fontSize, weight: .heavy), .foregroundColor: color]
            str = NSAttributedString(string: text, attributes: attrs)
            fontSize *= 0.9
        } while str.size().width > rect.width && fontSize > 8
        let b = str.size()
        str.draw(at: CGPoint(x: rect.midX - b.width / 2, y: rect.midY - b.height / 2))
    }
}
