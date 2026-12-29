import Foundation

/// 声で唱えた言葉の比べ方。音声認識が返した文の中に、決めた言葉が入っているかを調べる。
/// 認識は「開けごま」「ひらけゴマ」「ひらけ、ごま。」のように書き方がゆれるので、読みにそろえてから比べる。
public enum SpokenWords {
    /// 作る画面の入力欄の区切り。「ひらけごま、オープンセサミ」のように、いくつでも書ける
    public static let separator = "、"
    /// ★仮：これより短い言葉は、ふつうの会話にもまざりやすいので注意を出す
    public static let shortLength = 3

    /// 入力欄の文字 → 言葉の列（書いている途中の区切りが消えないよう、空も残す）
    public static func split(_ text: String) -> [String] {
        text.split(omittingEmptySubsequences: false) { "、,，\n".contains($0) }.map(String.init)
    }

    public static func join(_ words: [String]) -> String { words.joined(separator: separator) }

    /// 空のものを除いた、使える言葉
    public static func usable(_ words: [String]) -> [String] {
        words.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !plain($0).isEmpty }
    }

    /// 聞こえた文（認識の候補）のどれかに、決めた言葉のどれかが入っているか
    public static func matches(_ words: [String], heard texts: [String]) -> Bool {
        let words = usable(words)
        guard !words.isEmpty else { return false }
        return texts.contains { text in words.contains { contains($0, in: text) } }
    }

    static func contains(_ word: String, in text: String) -> Bool {
        let w = plain(word), t = plain(text)
        guard !w.isEmpty, !t.isEmpty else { return false }
        if w.count == 1 { return isSingle(w, saidIn: text) }
        if t.contains(w) { return true }
        if matchesAroundKanji(Array(fold(w)), Array(fold(t))) { return true }
        let wr = reading(word), tr = reading(text)
        guard !wr.isEmpty else { return false }
        if tr.contains(wr) { return true }
        let miss = allowedMisses(wr.count)
        return miss > 0 && nearestDistance(of: Array(wr), in: Array(tr)) <= miss
    }

    /// 1 文字だけの答え（「N」「7」など）。文の中のどこにでも入っていそうなので、その文字だけを言ったときに合う
    static func isSingle(_ letter: String, saidIn text: String) -> Bool {
        let said = Answers.normalize(text)
        if said == letter || names[letter]?.contains(said) == true { return true }
        let names = names[letter] ?? []
        guard let c = letter.first, c.isASCII else {
            return fold(plain(text)) == fold(letter) || reading(text) == reading(letter)
        }
        // 「えぬ」「なな」のような 2 文字以上の読みは、漢字で返ってきても読みで比べる
        if names.contains(where: { !$0.contains("ー") && $0.count > 1 && reading($0) == reading(text) }) { return true }
        // 「答えは N」のように、ほかの英数字とくっついていなければ合う
        let chars = Array(said)
        return chars.indices.contains { i in
            chars[i] == c && !(i > 0 && chars[i - 1].isASCII) && !(i + 1 < chars.count && chars[i + 1].isASCII)
        }
    }

    /// アルファベットと数字の読み方。短い読みは聞きまちがえやすいので、のばす音まで合ったときだけ（「しー」は合うが「し」は合わない）
    private static let names: [String: [String]] = [
        "a": ["えー", "えい"], "b": ["びー", "びい"], "c": ["しー", "しい"], "d": ["でぃー", "でー"], "e": ["いー", "いい"],
        "f": ["えふ"], "g": ["じー", "じい"], "h": ["えいち", "えっち"], "i": ["あい"], "j": ["じぇー", "じぇい"], "k": ["けー", "けい"],
        "l": ["える"], "m": ["えむ"], "n": ["えぬ", "えん"], "o": ["おー", "おう"], "p": ["ぴー", "ぴい"], "q": ["きゅー", "きゅう"],
        "r": ["あーる"], "s": ["えす"], "t": ["てぃー", "てー"], "u": ["ゆー", "ゆう"], "v": ["ぶい", "ゔぃー"], "w": ["だぶりゅー", "だぶる"],
        "x": ["えっくす"], "y": ["わい"], "z": ["ぜっと", "ずぃー"],
        "0": ["ぜろ", "れい"], "1": ["いち", "一"], "2": ["にー", "二"], "3": ["さん", "三"], "4": ["よん", "四"], "5": ["ごー", "五"],
        "6": ["ろく", "六"], "7": ["なな", "しち", "七"], "8": ["はち", "八"], "9": ["きゅう", "九"],
    ]

    /// ★仮：長い言葉ほど、少しの聞きまちがいを許す（5 文字から 1 文字、9 文字から 2 文字）
    static func allowedMisses(_ length: Int) -> Int { length >= 9 ? 2 : length >= 5 ? 1 : 0 }

    /// 書き方のゆれをそろえる（答えの判定と同じ決まり＋のばす音を除く）
    static func plain(_ s: String) -> String { Answers.normalize(s).filter { $0 != "ー" } }

    /// 読み（ひらがな）。漢字のある所だけ読みに直し、小さい字・ぢ・づもそろえる
    static func reading(_ s: String) -> String {
        let text = s.precomposedStringWithCompatibilityMapping as NSString
        guard let tokenizer = CFStringTokenizerCreate(nil, text, CFRange(location: 0, length: text.length),
                                                      kCFStringTokenizerUnitWord, Locale(identifier: "ja") as CFLocale) else { return plain(s) }
        var out = "", end = 0
        while CFStringTokenizerAdvanceToNextToken(tokenizer) != [] {
            let r = CFStringTokenizerGetCurrentTokenRange(tokenizer)
            if r.location > end { out += text.substring(with: NSRange(location: end, length: r.location - end)) }
            let token = text.substring(with: NSRange(location: r.location, length: r.length))
            out += token.unicodeScalars.contains(where: \.properties.isIdeographic) ? kana(tokenizer) ?? token : token
            end = r.location + r.length
        }
        if end < text.length { out += text.substring(from: end) }
        return fold(plain(out))
    }

    private static func fold(_ s: String) -> String { String(s.map { same[$0] ?? $0 }) }

    /// 漢字は読み方がいくつもある（開け＝ひらけ・あけ）ので、漢字 1 つを「かな 1〜4 文字のどれか」とみなして比べる。
    /// ★仮：漢字のほかに 3 文字以上、言葉の半分以上が合っているときだけ
    static func matchesAroundKanji(_ word: [Character], _ text: [Character]) -> Bool {
        func isKanji(_ c: Character) -> Bool { c.unicodeScalars.first?.properties.isIdeographic == true }
        guard word.contains(where: isKanji) || text.contains(where: isKanji) else { return false }
        func go(_ i: Int, _ j: Int, _ same: Int) -> Bool {
            if i == word.count { return same >= 3 && same * 2 >= word.count }
            guard j < text.count else { return false }
            if word[i] == text[j] { return go(i + 1, j + 1, same + 1) }
            switch (isKanji(word[i]), isKanji(text[j])) {
            case (false, true):
                return (1...4).contains { n in
                    i + n <= word.count && !word[i..<(i + n)].contains(where: isKanji) && go(i + n, j + 1, same)
                }
            case (true, false):
                return (1...4).contains { n in
                    j + n <= text.count && !text[j..<(j + n)].contains(where: isKanji) && go(i + 1, j + n, same)
                }
            default: return false
            }
        }
        return text.indices.contains { go(0, $0, 0) }
    }

    private static func kana(_ tokenizer: CFStringTokenizer) -> String? {
        guard let latin = CFStringTokenizerCopyCurrentTokenAttribute(tokenizer, kCFStringTokenizerAttributeLatinTranscription) as? String
        else { return nil }
        return latin.applyingTransform(.latinToHiragana, reverse: false)
    }

    /// 耳では区別しにくい字を、同じとみなす
    private static let same: [Character: Character] = [
        "ぁ": "あ", "ぃ": "い", "ぅ": "う", "ぇ": "え", "ぉ": "お", "っ": "つ", "ゃ": "や", "ゅ": "ゆ", "ょ": "よ", "ゎ": "わ",
        "ぢ": "じ", "づ": "ず", "を": "お",
    ]

    /// 文の中で、いちばん似ている所とのちがいの数（足りない・多い・ちがう字の数）
    static func nearestDistance(of word: [Character], in text: [Character]) -> Int {
        var row = [Int](repeating: 0, count: text.count + 1)
        for (i, w) in word.enumerated() {
            var next = [i + 1]
            for (j, t) in text.enumerated() {
                next.append(min(row[j] + (w == t ? 0 : 1), row[j + 1] + 1, next[j] + 1))
            }
            row = next
        }
        return row.min() ?? word.count
    }
}

extension Engine {
    /// いま唱えると何か起きるかもしれない言葉（叫んで答える謎の正解と、まだ動いていない仕掛けのもの）。音声認識に「この言葉が来やすい」と教える
    public func spokenWords(in state: GameState) -> [String] {
        guard !state.cleared else { return [] }
        var seen = Set<String>()
        return waitingWords(in: state).flatMap(SpokenWords.usable).filter { seen.insert($0).inserted }
    }

    /// 聞こえた文に、いま待っている言葉が入っているか。
    /// 入っているときだけ、できごと speak を送る（ふつうの話し声では、何も起こさない）
    public func hears(_ texts: [String], in state: GameState) -> Bool {
        !state.cleared && waitingWords(in: state).contains { SpokenWords.matches($0, heard: texts) }
    }

    /// いま叫んで答えられる謎（カードが出ていて、まだ解いていないもの）と、その正解
    func spokenAnswers(in state: GameState) -> [(id: String, answers: [String])] {
        course.answerIDs.filter { course.isSpoken($0) && isAvailable($0, in: state) && !state.isSolved($0) }
            .map { ($0, course.turn($0)?.answers ?? course.question($0)?.answers ?? []) }
    }

    private func waitingWords(in state: GameState) -> [[String]] {
        spokenAnswers(in: state).map(\.answers) + speakTriggers(in: state)
    }

    private func speakTriggers(in state: GameState) -> [[String]] {
        course.gimmicks.filter { isPending($0, in: state) }.flatMap { g -> [[String]] in
            var triggers = [g.trigger]
            if case .sequence(let steps, _)? = g.memory { triggers = steps }
            return triggers.compactMap { if case .speak(let w) = $0 { w } else { nil } }
        }
    }
}
