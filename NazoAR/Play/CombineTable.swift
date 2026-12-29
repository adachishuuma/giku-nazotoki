import NazoCore
import SwiftUI

/// 合わせる台（画面19）。置いた写真・アイテムを指でドラッグして並べる。
/// 写真どうしは、横に近づけるとぴたっとくっつく（1 枚の長い絵のように）。合わせるときは、左から順に並べた順番で送る。
struct CombineTable: View {
    var vm: PlayViewModel
    @Binding var table: [String]
    /// 台の上の位置（真ん中の点）。まだ動かしていない物は、置いた順に左から並べる
    @Binding var positions: [String: CGPoint]
    /// つかんでいる間は true（持ち物の画面のスクロールとシートを閉じる動きを止め、縦にも動かせるように）
    @Binding var isDragging: Bool
    /// 写真の下から台へドラッグしてきた物
    var onDrop: ([String]) -> Void

    static let height: CGFloat = 230
    static let photoSize: CGFloat = 70
    /// くっつく近さ（pt）
    static let snap: CGFloat = 22

    @State private var dragStart: CGPoint?
    @State private var dragging: String?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                if table.isEmpty {
                    Text("合わせる台（ドラッグか「台に置く」）")
                        .foregroundStyle(.secondary)
                        .frame(width: geo.size.width, height: Self.height)
                }
                ForEach(table, id: \.self) { id in
                    tile(id)
                        .scaleEffect(dragging == id ? 1.08 : 1)
                        .shadow(color: .black.opacity(dragging == id ? 0.35 : 0), radius: 6)
                        .zIndex(dragging == id ? 1 : 0)
                        .position(Self.position(of: id, in: table, positions: positions))
                        .highPriorityGesture(drag(id, size: geo.size))
                        .overlay(alignment: .topTrailing) {
                            if dragging == nil {
                                Button { withAnimation { remove(id) } } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 18))
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, .black.opacity(0.6))
                                }
                                .offset(x: 8, y: -8)
                                .accessibilityLabel("台から外す")
                            }
                        }
                }
            }
        }
        .frame(height: Self.height)
        .frame(maxWidth: .infinity)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(PlayStyle.gold, style: StrokeStyle(lineWidth: 2, dash: [6])))
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { ids, _ in
            onDrop(ids)
            return true
        }
    }

    // MARK: 見た目

    @ViewBuilder private func tile(_ id: String) -> some View {
        if vm.state.photo(id) != nil {
            Group {
                if let image = vm.photoImage(id) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Color(.systemGray4).overlay { Text("🖼️") }
                }
            }
            .frame(width: Self.photoSize, height: Self.photoSize)
            .clipped()
            .accessibilityLabel("台の写真")
        } else {
            Text(vm.course.item(id)?.icon ?? "")
                .font(.system(size: 30))
                .frame(width: 56, height: 56)
                .background(Color(.systemGray5), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityLabel(vm.course.item(id)?.name ?? "")
        }
    }

    // MARK: 動かす

    private func drag(_ id: String, size: CGSize) -> some Gesture {
        // 触れた瞬間からつかむ（縦の動きをスクロールに取られないように）
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if dragStart == nil {
                    dragStart = Self.position(of: id, in: table, positions: positions)
                    dragging = id
                    isDragging = true
                }
                guard let start = dragStart else { return }
                positions[id] = CGPoint(x: start.x + v.translation.width, y: start.y + v.translation.height)
            }
            .onEnded { _ in
                dragStart = nil
                dragging = nil
                isDragging = false
                guard var p = positions[id] else { return }
                // 台の外へ大きく出したら、台から外す
                if p.y < -30 || p.y > Self.height + 30 {
                    withAnimation { remove(id) }
                    return
                }
                let half = (vm.state.photo(id) != nil ? Self.photoSize : 56) / 2
                p.x = min(max(p.x, half), size.width - half)
                p.y = min(max(p.y, half), Self.height - half)
                if vm.state.photo(id) != nil, let snapped = snap(id, p) {
                    p = snapped
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }
                withAnimation(.spring(duration: 0.25)) { positions[id] = p }
            }
    }

    /// ほかの写真の左右にくっつける
    private func snap(_ id: String, _ p: CGPoint) -> CGPoint? {
        let w = Self.photoSize
        for other in table where other != id && vm.state.photo(other) != nil {
            let o = Self.position(of: other, in: table, positions: positions)
            guard abs(p.y - o.y) < w * 0.6 else { continue }
            if abs(p.x - (o.x + w)) < Self.snap { return CGPoint(x: o.x + w, y: o.y) }
            if abs(p.x - (o.x - w)) < Self.snap { return CGPoint(x: o.x - w, y: o.y) }
        }
        return nil
    }

    private func remove(_ id: String) {
        table.removeAll { $0 == id }
        positions[id] = nil
    }

    // MARK: 位置と順番

    /// 置いた物の位置。動かしていなければ、置いた順に左から
    static func position(of id: String, in table: [String], positions: [String: CGPoint]) -> CGPoint {
        if let p = positions[id] { return p }
        let i = table.firstIndex(of: id) ?? 0
        return CGPoint(x: 45 + CGFloat(i) * 85, y: height / 2)
    }

    /// 合わせるときの順番：左から（同じくらいの横位置なら上から）
    static func ordered(_ table: [String], positions: [String: CGPoint]) -> [String] {
        table.sorted {
            let a = position(of: $0, in: table, positions: positions), b = position(of: $1, in: table, positions: positions)
            return abs(a.x - b.x) > 1 ? a.x < b.x : a.y < b.y
        }
    }
}
