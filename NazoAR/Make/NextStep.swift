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
        if let focus { content.focused(focus, equals: field).tutorialSpot(.field(field)) } else { content.tutorialSpot(.field(field)) }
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
        #if DEBUG
        if MovieDemo.scene == "place" { return "置きたい所までスマホを持っていこう" }
        #endif
        return ar.tracking != .normal ? "部屋をゆっくり映そう" : ar.canPlaceNow ? "置きたい所でスマホを止めて「ここに置く」" : "置きたい所までスマホを持っていこう"
    }

    static func map(ar: ARController) -> String {
        ar.canSaveMap ? "「地図を保存」を押そう" : "部屋をぐるっと映そう"
    }
}

/// 置く画面の目印：「このスマホの位置に置きます」。置くのはカメラの先ではなくスマホそのものの位置なので、
/// 真ん中の照準の代わりに、スマホの絵と下向きの矢印で見せる
struct HandSpotMark: View {
    @State private var moved = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottom) {
                Image(systemName: "iphone").font(.system(size: 30))
                Image(systemName: "arrow.down").font(.caption.bold()).foregroundStyle(PlayStyle.gold)
                    .offset(y: moved ? 14 : 8)
            }
            .frame(width: 34, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text("このスマホの位置に置きます").font(.subheadline.bold())
                Text("置きたい所まで持っていって、止めてね").font(.caption)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.black.opacity(0.55), in: Capsule())
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { moved = true }
        }
    }
}

/// カメラの上に出す動く絵。体をどう動かすかを、文字なしで見せる
struct CameraHint: View {
    enum Phase: Hashable {
        /// スマホを左右に動かして部屋を映す
        case sweep
        /// 置きたい所へスマホを持っていく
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
                    Image(systemName: "iphone").font(.system(size: 32)).offset(x: moved ? 10 : -6)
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
