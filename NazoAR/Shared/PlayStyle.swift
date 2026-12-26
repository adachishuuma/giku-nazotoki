import SwiftUI

/// 見た目の数値（play-screens.md 8 章）
enum PlayStyle {
    static let blue = Color(hex: 0x004E97)
    static let gold = Color(hex: 0xF4A900)
    static let green = Color(hex: 0x1F9A5A)
    static let red = Color(hex: 0xD64545)
    static let glow = Color(hex: 0xFFE27A)

    // 文字に使う色（朝陽）。上の色は塗り用で、文字にすると明るい画面・暗い画面のどちらかで読めないため、分けて持つ
    static let blueText = Color(light: 0x004E97, dark: 0x6DB3FF)
    static let goldText = Color(light: 0x8A5A00, dark: 0xF4A900)
    static let greenText = Color(light: 0x167A45, dark: 0x3CCB7F)
    static let redText = Color(light: 0xB83232, dark: 0xFF7B7B)

    static let barBackground = Color.black.opacity(0.7)
    static let badgeBackground = Color.black.opacity(0.6)

    // ふつうの設定で 22・15・12pt。端末の「文字を大きく」に合わせて変わる
    static let title = Font.title2.bold()
    static let body = Font.subheadline
    static let small = Font.caption

    static let minTap: CGFloat = 44
    static let badgeRadius: CGFloat = 14
    static let barRadius: CGFloat = 18
    static let cardRadius: CGFloat = 16
    static let sheetRadius: CGFloat = 20
}

extension Color {
    /// 明るい画面と暗い画面で変わる色
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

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
    var textColor: Color = .white
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.bold())
            .foregroundStyle(isEnabled ? textColor : .white)
            .frame(maxWidth: .infinity, minHeight: PlayStyle.minTap)
            .background((isEnabled ? color : .gray).opacity(configuration.isPressed ? 0.7 : 1), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// 文字だけのボタン。文字のまわりまで押せるように、44pt の範囲を持たせる
struct TextButtonStyle: ButtonStyle {
    var color: Color = PlayStyle.blueText
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isEnabled ? color : .secondary)
            .padding(.horizontal, 12)
            .frame(minWidth: PlayStyle.minTap, minHeight: PlayStyle.minTap)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

/// シートの右上の閉じるボタン
struct SheetCloseButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .font(.title2)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.secondary)
                .frame(width: PlayStyle.minTap, height: PlayStyle.minTap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("閉じる")
    }
}

/// 黒い半透明の札
struct Badge: View {
    var text: String
    var color: Color = PlayStyle.badgeBackground
    var textColor: Color = .white
    var body: some View {
        Text(text)
            .font(.caption.bold())
            .lineLimit(1)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .foregroundStyle(textColor)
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
