import NazoCore
import SwiftUI

/// 遊び方・ルール。コース一覧・スタートの画面・一時停止のどこからでも開ける。
/// 書いてある決まりを変えたら（まちがいの回数・下のボタン・道具など）、ここも直す。
struct RulesView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("ゲームの進め方") {
                    step(1, "部屋で 光をさがす", "スマホで部屋を映して歩こう。小さな光が 謎の目印。見つけたらタップ！")
                    step(2, "謎を解いて 答えを入れる", "ノートに書いて考えられるよ。正解すると 宝石がもらえる。")
                    step(3, "合言葉を 見つける", "「こたえ」で 色のついた文字を 順につなごう。合言葉か、次のヒントになるよ。入れる所は「地図」。")
                    step(4, "最後の「大謎」を解いたら 脱出！", "今までの謎や 部屋の場所が、ヒントになることもあるよ。")
                }
                Section {
                    row("⚠️", "道具やカギを 合わない所に \(Engine.maxWrongUses)回使うと 終わり", "持ち物を部屋で使うときは、よく考えてから。空中ペンは 何回使っても 大丈夫。")
                    row("⏱️", "制限時間がある コースもある", "右上が 残り時間。時間切れになっても、続けて遊べるよ。")
                    row("🙆", "答えは 何回まちがえても 大丈夫", "思いついたら、どんどん入れてみよう。")
                } header: {
                    Text("ゲームオーバーに 注意").foregroundStyle(PlayStyle.redText)
                }
                Section("画面の下の ボタン") {
                    row("🎒", "持ち物", "道具・カギ・拾ったメモが入っている")
                    row("🗺️", "地図", "どこまで解いたか、あやしい うわさ、合言葉の入力")
                    row("✅", "こたえ", "解いた謎の答えと、合言葉に使う文字")
                    row("📓", "ノート", "指で自由に書ける メモ帳")
                    row("💡", "ヒント", "こまったら 少しずつ見られる（何回でも）")
                    row("☰", "メニュー", "時間を止めて休む・場所がずれたときに合わせ直す・この説明を見る")
                }
                Section("部屋で できること") {
                    row("👆", "タップ", "光や宝箱、落ちているメモを さわる")
                    row("👁️", "じっと見つめる", "真ん中の丸を 合わせて、そのまま待つ")
                    row("🚶", "近づく", "あやしい所には スマホを近づけてみよう")
                    row("✋", "こする", "指で 画面を ゴシゴシ")
                    row("🕰️", "時計を 使う", "持ち物の時計を 氷や 日めくりに 使うと、時間を 進められるよ")
                    row("🌻", "部屋の 時間を 変える", "上に 時刻や「100年前」が 出ている部屋では、時計で 時間を 行き来できる。物や 持ち物が 変わったり、昔に したことが 未来に のこったり するよ")
                }
                Section("早わざの 星") {
                    row("⭐️", "手がかりが ふえる前に 解くと、星が多い", "「じわじわ手がかり」の謎は、待つと 手がかりが ふえて、もらえる星が へるよ。")
                }
                Section {
                    row("1️⃣", "「持ち物」で 使いたい物をタップ", nil)
                    row("2️⃣", "「道具を使う」か「部屋で使う」を押す", nil)
                    row("3️⃣", "出てきた絵を、使いたい所まで 指で動かす", "空中ペンだけは、画面に そのまま線を描く")
                } header: {
                    Text("持ち物の 使い方")
                } footer: {
                    Text("持ち物どうしを「合わせる台」に置いて、合体できることも あるよ。")
                }
                Section("はじめる前に") {
                    row("🔆", "部屋を 明るくする", "暗いと、謎の場所が ずれてしまうよ")
                    row("🦶", "まわりに 気をつけて歩く", "画面ばかり見ていると あぶないよ")
                    row("💾", "とちゅうで やめても大丈夫", "次に開いたとき、続きから遊べる")
                }
            }
            .navigationTitle("遊び方・ルール")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("とじる") { dismiss() } } }
        }
    }

    private func step(_ n: Int, _ title: String, _ detail: String) -> some View {
        line(title, detail) {
            Text("\(n)").font(.headline).foregroundStyle(.white)
                .frame(width: 30, height: 30).background(PlayStyle.blue, in: Circle())
        }
    }

    private func row(_ icon: String, _ title: String, _ detail: String?) -> some View {
        line(title, detail) { Text(icon).font(.title2).accessibilityHidden(true) }
    }

    private func line(_ title: String, _ detail: String?, @ViewBuilder icon: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 12) {
            icon().frame(width: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}

/// 遊び方を開くボタン（開く画面ごと持っている）
struct RulesButton: View {
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Label("遊び方・ルールを見る", systemImage: "book.fill").frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.bordered)
        .tint(PlayStyle.blueText)
        .font(.headline)
        .sheet(isPresented: $open) { RulesView() }
    }
}

extension View {
    /// 左にスワイプで「削除」。まちがえて消さないように、押したあと必ず聞くこと
    /// （role を .destructive にすると、聞いている間に行が消えて見えるので、色だけ赤にする）
    func swipeToDelete(_ action: @escaping () -> Void) -> some View {
        swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(action: action) { Label("削除", systemImage: "trash.fill") }.tint(PlayStyle.red)
        }
    }
}
