import SwiftUI

/// 作り方の練習（スポットライトの案内）で、明るく抜く所
enum TutorialSpot: Hashable {
    /// 入力欄（作る手順の欄）
    case field(StepField)
    /// キーワードのページの「このキーワードにする」
    case keywordApply
    /// 置く画面の「ここに置く」
    case place
    /// 置く画面の「地図を保存」
    case mapSave
    /// 下の「次へ」「はじめる」「完成！」
    case next
}

/// 抜く所の、画面の上の位置。練習のときだけ、作る手順の画面が 1 つ持つ
@MainActor @Observable
final class TutorialSpots {
    var frames: [TutorialSpot: CGRect] = [:]
}

extension EnvironmentValues {
    /// 練習のときだけ入る（ふだんは nil で、位置を測らない）
    @Entry var tutorialSpots: TutorialSpots? = nil
}

private struct TutorialSpotModifier: ViewModifier {
    var spot: TutorialSpot
    @Environment(\.tutorialSpots) private var spots

    func body(content: Content) -> some View {
        if let spots {
            content
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { spots.frames[spot] = $0 }
                .onDisappear { spots.frames[spot] = nil }
        } else {
            content
        }
    }
}

extension View {
    /// 作り方の練習で、スポットライトを当てられるようにする
    func tutorialSpot(_ spot: TutorialSpot) -> some View { modifier(TutorialSpotModifier(spot: spot)) }
}

/// 作り方の練習の 1 歩：明るく抜く所と、案内の文
struct TutorialStep: Equatable {
    var spots: [TutorialSpot]
    var text: String
}

/// 画面を暗くして、やる所だけ明るく抜く。抜いた所の外は押せない（半強制）。
/// 抜く所がまだ画面に出ていないときは、暗くせず案内だけ出す（押せなくなって進めなくなるのを防ぐ）
struct SpotlightOverlay: View {
    var step: TutorialStep
    var frames: [TutorialSpot: CGRect]
    var onQuit: () -> Void

    var body: some View {
        GeometryReader { geo in
            let box = geo.frame(in: .global)
            let rects = step.spots.compactMap { frames[$0] }.filter { $0.width > 0 && $0.height > 0 }
            let hole = rects.dropFirst().reduce(rects.first ?? .null) { $0.union($1) }
                .offsetBy(dx: -box.minX, dy: -box.minY)
                .insetBy(dx: -8, dy: -8)
            let local = CGRect(origin: .zero, size: box.size)
            let shown = !hole.isNull && local.intersects(hole)
            ZStack(alignment: .topLeading) {
                if shown {
                    let shape = HoleShape(hole: hole)
                    shape
                        .fill(.black.opacity(0.58), style: FillStyle(eoFill: true))
                        .contentShape(shape, eoFill: true)
                        // 抜いた所の外を押しても、何も起きない
                        .onTapGesture {}
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(PlayStyle.gold, lineWidth: 3)
                        .frame(width: hole.width, height: hole.height)
                        .offset(x: hole.minX, y: hole.minY)
                        .allowsHitTesting(false)
                }
                bubble
                    .frame(width: max(0, local.width - 32))
                    .offset(x: 16, y: bubbleY(hole: shown ? hole : nil, in: local))
            }
            .animation(.easeInOut(duration: 0.25), value: hole)
        }
    }

    /// 抜いた所の下に余白があれば下、なければ上。抜く所がなければ上の方
    private func bubbleY(hole: CGRect?, in box: CGRect) -> CGFloat {
        guard let hole else { return 12 }
        let height: CGFloat = 112
        if hole.maxY + 10 + height < box.maxY { return hole.maxY + 10 }
        return max(8, hole.minY - 10 - height)
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "hand.point.up.left.fill").foregroundStyle(PlayStyle.gold)
                Text("作り方の練習").font(.caption.bold()).foregroundStyle(PlayStyle.gold)
                Spacer()
                Button("練習をやめる", action: onQuit)
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.85))
            }
            Text(step.text)
                .font(.headline)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(Color(red: 0.08, green: 0.12, blue: 0.2).opacity(0.94), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(PlayStyle.gold.opacity(0.8), lineWidth: 1.5))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("作り方の練習：\(step.text)")
    }
}

/// 全体から、抜く所を除いた形（偶奇で塗る）
private struct HoleShape: Shape {
    var hole: CGRect

    func path(in rect: CGRect) -> Path {
        var p = Path(rect.insetBy(dx: -2000, dy: -2000))
        p.addRoundedRect(in: hole, cornerSize: CGSize(width: 12, height: 12))
        return p
    }
}
