import SwiftUI

/// 見た目の数値（play-screens.md 8 章）
enum PlayStyle {
    static let blue = Color(hex: 0x004E97)
    static let gold = Color(hex: 0xF4A900)
    static let green = Color(hex: 0x1F9A5A)
    static let red = Color(hex: 0xD64545)
    static let glow = Color(hex: 0xFFE27A)
    static let barBackground = Color.black.opacity(0.7)
    static let badgeBackground = Color.black.opacity(0.6)

    static let title = Font.system(size: 22, weight: .bold)
    static let body = Font.system(size: 15)
    static let small = Font.system(size: 12)

    static let minTap: CGFloat = 44
    static let badgeRadius: CGFloat = 14
    static let barRadius: CGFloat = 18
    static let cardRadius: CGFloat = 16
    static let sheetRadius: CGFloat = 20
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

/// 青い大きなボタン
struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = PlayStyle.blue
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: PlayStyle.minTap)
            .background(color.opacity(configuration.isPressed ? 0.7 : 1), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// 黒い半透明の札
struct Badge: View {
    var text: String
    var color: Color = PlayStyle.badgeBackground
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(color, in: RoundedRectangle(cornerRadius: PlayStyle.badgeRadius))
    }
}

func formatTime(_ seconds: Double) -> String {
    let s = max(0, Int(seconds))
    return String(format: "%d:%02d", s / 60, s % 60)
}

import NazoCore

/// RealityKit の Event と名前がぶつかるので、エンジンのできごとはこの名前で使う
typealias GameEvent = NazoCore.Event
