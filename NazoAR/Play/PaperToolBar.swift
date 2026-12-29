import NazoCore
import SwiftUI

/// 開いている紙のいちばん下に出す持ち物。紙を閉じなくても道具を使える（道具は、いま見ている紙に効く）。
/// どの紙にも同じものを出すので、このボタンがあること自体はヒントにならない
struct PaperToolBar: View {
    var vm: PlayViewModel
    @State private var showing = false
    /// 持ち物を選んだときのひとこと（メモなら中身）
    @State private var note: String?

    var body: some View {
        VStack(spacing: 8) {
            // 部屋の画面のお知らせは紙の後ろにかくれるので、ここにも出す
            if let b = vm.banner {
                BannerView(text: b.text).id(b.id).transition(.opacity)
            }
            if vm.holdsMegaphone {
                MegaphonePanel(vm: vm)
                HStack {
                    Text("📢 拡声器を持っている").font(.system(size: 14, weight: .bold)).foregroundStyle(MapPaper.ink)
                    Spacer()
                    Button("しまう") { vm.heldItem = nil }
                        .font(.system(size: 14, weight: .bold))
                        .buttonStyle(TextButtonStyle(color: MapPaper.red))
                }
            } else {
                if showing { itemRow }
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { showing.toggle() }
                    note = nil
                    vm.newItemDot = false
                } label: {
                    Label { Text(showing ? "持ち物をとじる" : "持ち物を見る") } icon: { Text("🎒") }
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: PlayStyle.minTap)
                        .background(PlayStyle.barBackground, in: RoundedRectangle(cornerRadius: PlayStyle.barRadius))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(MapPaper.base)
        .overlay(alignment: .top) { MapPaper.ink.opacity(0.3).frame(height: 1) }
        .animation(.easeInOut(duration: 0.25), value: vm.banner)
        .environment(\.colorScheme, .light)
    }

    private var itemRow: some View {
        let items = vm.state.inventory.filter { !vm.isPhoto($0) }
        return VStack(alignment: .leading, spacing: 8) {
            if let note {
                ScrollView {
                    Text(note).font(.subheadline.bold()).foregroundStyle(MapPaper.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 110)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 10))
            }
            if items.isEmpty {
                Text("まだ何も持っていない").font(.subheadline).foregroundStyle(MapPaper.ink)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items, id: \.self) { id in
                        let item = vm.course.item(id)
                        Button { choose(id) } label: {
                            VStack(spacing: 2) {
                                Text(item?.icon ?? "📦").font(.system(size: 24))
                                Text(item?.name ?? id).font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .foregroundStyle(MapPaper.ink)
                            .frame(width: 78, height: 60)
                            .background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MapPaper.ink.opacity(0.4)))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func choose(_ id: String) {
        if id == ToolKind.megaphone.itemID {
            showing = false
            note = nil
            vm.heldItem = id
        } else if Course.isMemo(id) {
            note = vm.course.item(id)?.text ?? ""
        } else {
            // 紙に使って効くのは、今は拡声器だけ。ためしただけなので、まちがいには数えない ★仮
            note = "\(vm.course.item(id)?.name ?? "")を 紙に 使ってみた… 何も 起きないみたい"
        }
    }
}
