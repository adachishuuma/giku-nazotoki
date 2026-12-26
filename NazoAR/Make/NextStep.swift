import ARKit
import NazoCore
import SwiftUI

/// 作る手順の入力欄
enum StepField: Hashable {
    case title, story, prompt, answer
}

extension EnvironmentValues {
    /// どの欄にキーボードを出すか。手順の画面が 1 つだけ持つ
    @Entry var stepFocus: FocusState<StepField?>.Binding? = nil
}

private struct StepFieldModifier: ViewModifier {
    var field: StepField
    @Environment(\.stepFocus) private var focus

    func body(content: Content) -> some View {
        if let focus { content.focused(focus, equals: field) } else { content }
    }
}

extension View {
    /// 下の「書く」ボタンで、この欄にキーボードを出せるようにする
    func stepField(_ field: StepField) -> some View { modifier(StepFieldModifier(field: field)) }
}

/// カメラの画面で、今やること（短く 1 つ）
@MainActor
enum CameraTodo {
    static func place(ar: ARController) -> String {
        ar.tracking != .normal ? "部屋をゆっくり映そう" : ar.canPlaceNow ? "「ここに置く」を押そう" : "置きたい所に向けよう"
    }

    static func map(ar: ARController) -> String {
        ar.canSaveMap ? "「地図を保存」を押そう" : "部屋をぐるっと映そう"
    }
}

/// カメラの上に出す動く絵。体をどう動かすかを、文字なしで見せる
struct CameraHint: View {
    enum Phase: Hashable {
        /// スマホを左右に動かして部屋を映す
        case sweep
        /// 置きたい所へ向ける
        case aim
        /// 下のボタンを押す
        case press
    }

    var phase: Phase
    @State private var moved = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch phase {
            case .sweep:
                HStack(spacing: 14) {
                    Image(systemName: "arrow.left").font(.title3.bold())
                    Image(systemName: "iphone").font(.system(size: 38)).rotationEffect(.degrees(moved ? 14 : -14)).offset(x: moved ? 14 : -14)
                    Image(systemName: "arrow.right").font(.title3.bold())
                }
            case .aim:
                HStack(spacing: 10) {
                    Image(systemName: "iphone").font(.system(size: 32)).rotationEffect(.degrees(35)).offset(x: moved ? 4 : -4)
                    Image(systemName: "arrow.right").font(.headline).foregroundStyle(PlayStyle.gold)
                    Image(systemName: "table.furniture.fill").font(.system(size: 30))
                }
            case .press:
                Image(systemName: "arrow.down.circle.fill").font(.system(size: 42)).foregroundStyle(.black, PlayStyle.gold)
                    .offset(y: moved ? 5 : -5)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.black.opacity(phase == .press ? 0 : 0.5), in: Capsule())
        .allowsHitTesting(false)
        .accessibilityHidden(true)  // 同じことを上の一言で読み上げる
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { moved = true }
        }
    }
}
