import NazoCore
import SwiftUI

/// コース一覧の一番上：どうやって遊ぶかの 3 ステップと、新しく作るボタン
struct HowToCard: View {
    var onMake: () -> Void
    /// 遊び方を練習する（仮想の部屋）
    var onPlayTutorial: () -> Void = {}
    /// 作り方を練習する（案内つきで作る）
    var onMakeTutorial: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("部屋が 脱出ゲームになる").font(.system(size: 22, weight: .bold))
            HStack(alignment: .top, spacing: 4) {
                step("pencil.and.outline", "作る人", "部屋に謎を\nかくして置く")
                arrow
                step("iphone.gen3", "遊ぶ人", "スマホを受け取り\n謎を探して解く")
                arrow
                step("door.left.hand.open", "脱出！", "最後の謎を\n解いたらクリア")
            }
            // はじめての人が、全体の形（小問 → キーワード → 大謎）を先に分かるように
            CourseMovieButton()
            Button(action: onMake) {
                Label("新しいコースを作る", systemImage: "plus.circle.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            // 練習（チュートリアル）：押したときだけ始める
            HStack(spacing: 10) {
                Button(action: onPlayTutorial) {
                    Label("遊び方を練習", systemImage: "gamecontroller.fill")
                        .frame(maxWidth: .infinity)
                }
                Button(action: onMakeTutorial) {
                    Label("作り方を練習", systemImage: "hammer.fill")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .font(.subheadline.bold())
            .controlSize(.large)
            RulesButton()
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: PlayStyle.cardRadius))
    }

    private var arrow: some View {
        Image(systemName: "arrow.right").font(.subheadline.bold()).foregroundStyle(.tertiary).padding(.top, 16)
    }

    private func step(_ icon: String, _ who: String, _ what: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.title2).foregroundStyle(PlayStyle.blue)
                .frame(width: 48, height: 48)
                .background(PlayStyle.blue.opacity(0.12), in: Circle())
            Text(who).font(.system(size: 13, weight: .bold))
            Text(what).font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// コース 1 つのカード。遊べるなら「遊ぶ」、作りかけなら「続きを作る」を大きく出す
struct CourseCard: View {
    var course: Course
    var ready: Bool
    var isSample: Bool
    var hasSave: Bool
    var hasMap: Bool
    var onPlay: () -> Void
    var onEdit: () -> Void
    var onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                if isSample { tag("見本", PlayStyle.blue) }
                if ready {
                    tag(hasSave ? "とちゅうから遊べる" : "遊べる", PlayStyle.green)
                } else {
                    tag("作りかけ", PlayStyle.gold, dark: true)
                }
                Spacer()
                Menu {
                    Button("作る画面を開く", systemImage: "pencil", action: onEdit)
                    Button("消す", systemImage: "trash", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3).foregroundStyle(.secondary)
                        .frame(width: PlayStyle.minTap, height: 30)
                }
                .accessibilityLabel("ほかの操作")
            }
            Text(course.title.isEmpty ? "名前のないコース" : course.title)
                .font(.system(size: 20, weight: .bold))
            if let story = course.story.split(separator: "\n").first, !story.isEmpty {
                Text(story).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            HStack(spacing: 14) {
                info("puzzlepiece.fill", "謎 \(course.turns.flatMap(\.questions).count + 1)問")
                info("timer", course.timeLimitSec.map { "\($0 / 60)分" } ?? "時間なし")
                if hasMap { info("map.fill", "部屋の地図あり") }
            }
            if ready {
                HStack(spacing: 10) {
                    Button(action: onPlay) {
                        Label(hasSave ? "続きから遊ぶ" : "遊ぶ", systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Button(action: onEdit) {
                        Label("直す", systemImage: "pencil")
                            .frame(minWidth: 70, minHeight: PlayStyle.minTap)
                    }
                    .buttonStyle(.bordered)
                }
            } else {
                Text("まだ遊べません。続きを作って、最後の「完成」まで進めよう。")
                    .font(.footnote).foregroundStyle(.secondary)
                Button(action: onEdit) {
                    Label("続きを作る", systemImage: "pencil")
                }
                .buttonStyle(PrimaryButtonStyle(color: PlayStyle.gold, textColor: .black))
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: PlayStyle.cardRadius))
    }

    private func tag(_ text: String, _ color: Color, dark: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(dark ? .black : .white)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(color, in: Capsule())
    }

    private func info(_ icon: String, _ text: String) -> some View {
        Label(text, systemImage: icon).font(.footnote).foregroundStyle(.secondary)
    }
}
