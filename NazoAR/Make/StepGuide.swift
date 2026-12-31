import NazoCore
import SwiftUI

/// 「この画面でやること」。ほかの画面や「？」を見なくても、その画面だけで分かるように書く
struct PageGuide: Equatable {
    var what: String
    var example: String?
}

extension EnvironmentValues {
    /// 今のページの説明。手順の画面が入れる
    @Entry var pageGuide: PageGuide? = nil
    /// 書く間は説明を縮めて、入力欄とボタンがキーボードに隠れないようにする（枠ごと消すと、キーボードが閉じてしまう）
    @Entry var guideFolded = false
}

/// 入力のページのいちばん上に出す説明（Form の中に置く。書くときはスクロールで上に消える）
struct StepGuideSection: View {
    @Environment(\.pageGuide) private var guide
    @Environment(\.guideFolded) private var folded

    var body: some View {
        if let guide {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("この画面でやること", systemImage: "lightbulb.fill").font(.footnote.bold()).foregroundStyle(PlayStyle.goldText)
                    if !folded { Text(guide.what).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
                    if !folded, let example = guide.example {
                        Text("例）\(example)").font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
            }
            .listRowBackground(PlayStyle.gold.opacity(0.14))
        }
    }
}

/// ターンの流れの図（小問 → ヒントの言葉 → ターンの答え → 次へ）。今決める所に印を付ける
struct TurnFlowDiagram: View {
    enum Now { case word, answer }

    /// ヒントの言葉と、小問の答え（まだなら見本を出す）
    var word: String?
    var answers: [String]
    var turnAnswer: String?
    var now: Now
    var isLast: Bool

    var body: some View {
        let sample = word == nil
        let letters = Answers.letters(of: word ?? "つなげろ").map(String.init)
        let words = sample ? ["つき", "はな", "ひげ", "ふろ"] : letters.indices.map { answers.indices.contains($0) ? answers[$0] : "？" }
        VStack(alignment: .leading, spacing: 10) {
            if sample { Text("見本").font(.caption.bold()).foregroundStyle(.secondary) }
            step(1, "遊ぶ人が、小問（謎カード）を解く") {
                HStack(spacing: 6) {
                    ForEach(letters.indices, id: \.self) { i in marked(words[i], letters[i]) }
                }
            }
            step(2, "答えから 1文字ずつ集めると「ヒントの言葉」になる", now: now == .word) {
                Text("「\(letters.joined())」").font(.headline)
            }
            step(3, "ヒントの言葉のとおりにすると「ターンの答え」が見つかる", now: now == .answer) {
                Text(turnAnswer.map { "「\($0)」" } ?? "例：光を線でつなぐと「N」の形が見えた！").font(.subheadline.bold())
            }
            step(4, isLast ? "答えを入れると、最後の謎（大謎）へ進める" : "答えを入れると、次のターンへ進める") { EmptyView() }
        }
        .padding(.vertical, 4)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .combine)
    }

    private func step(_ n: Int, _ title: String, now: Bool = false, @ViewBuilder _ detail: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.footnote.bold()).foregroundStyle(now ? .black : .white)
                .frame(width: 24, height: 24).background(now ? PlayStyle.gold : PlayStyle.blue, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.footnote).fixedSize(horizontal: false, vertical: true)
                detail()
                if now {
                    Text("← 今ここを決めるよ").font(.caption.bold()).foregroundStyle(PlayStyle.goldText)
                }
            }
        }
    }

    /// 取り出す文字に色を付けた答え
    private func marked(_ text: String, _ letter: String) -> some View {
        // 答えがまだなら、入れる文字だけ見せる
        let all = Answers.isHiragana(text) ? Answers.letters(of: text).map(String.init) : [letter, "？"]
        let hit = all.firstIndex(of: letter)
        return HStack(spacing: 0) {
            ForEach(all.indices, id: \.self) { i in
                Text(all[i]).font(.subheadline.bold())
                    .foregroundStyle(i == hit ? Color.black : Color.primary)
                    .padding(.vertical, 2)
                    .background(i == hit ? PlayStyle.gold : .clear)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 5)
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.secondary.opacity(0.5)))
    }
}
