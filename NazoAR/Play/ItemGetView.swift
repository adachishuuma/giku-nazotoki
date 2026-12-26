import NazoCore
import SwiftUI

/// アイテムを手に入れたときの表示。「正解！」の後ろに隠れて見逃さないよう、閉じるまで出しておく。
struct ItemGetOverlay: View {
    var course: Course
    var owned: Set<String>
    var items: [ItemDef]
    /// カギのかけらがそろったときの案内など
    var note: String?
    var onInventory: () -> Void
    var onClose: () -> Void
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("手に入れた！")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(Color(hex: 0x8A5A00))
                HStack(alignment: .top, spacing: 16) {
                    ForEach(items.prefix(3), id: \.id) { item in
                        VStack(spacing: 6) {
                            ItemIconView(course: course, id: item.id, size: items.count == 1 ? 72 : 48, owned: owned)
                                .padding(12)
                                .background(PlayStyle.glow.opacity(0.6), in: Circle())
                                .scaleEffect(shown ? 1 : 0.3)
                            Text(item.name)
                                .font(.headline)
                                .multilineTextAlignment(.center)
                        }
                    }
                }
                if items.count > 3 { Text("ほか \(items.count - 3)つ").font(.subheadline) }
                if let note {
                    Text(note)
                        .font(.subheadline.bold())
                        .multilineTextAlignment(.center)
                        .foregroundStyle(PlayStyle.blue)
                }
                Text("🎒 持ち物に入ったよ").font(.footnote).foregroundStyle(.black.opacity(0.6))
                Button("続ける", action: onClose)
                    .buttonStyle(PrimaryButtonStyle())
                Button("持ち物を見る", action: onInventory)
                    .buttonStyle(TextButtonStyle(color: PlayStyle.blue))
            }
            .padding(22)
            .foregroundStyle(.black)
            .background(.white, in: RoundedRectangle(cornerRadius: PlayStyle.cardRadius))
            .padding(.horizontal, 22)
        }
        .onAppear { withAnimation(.spring(duration: 0.5, bounce: 0.4)) { shown = true } }
    }
}
