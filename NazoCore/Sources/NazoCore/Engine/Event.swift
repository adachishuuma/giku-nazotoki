import Foundation

/// できごと：AR や画面からエンジンへ渡すもの。
/// solved・itemGot・flagSet はエンジンが自分で起こす（連鎖）。
public enum Event: Equatable, Sendable {
    case start
    case tap(target: String)
    /// 画面中央が対象をとらえている時間（秒）。★仮：AR は 0.5 秒ごとに送る
    case lookAt(target: String, seconds: Double)
    case approach(target: String, distance: Double)
    case peek(target: String)
    /// 今の指の動きで往復した回数（1 往復ごとに送る。回数は 1 から増える）
    case rub(target: String, count: Int)
    case pinch(target: String)
    /// shape は AR 側で判定した形の名前
    case trace(target: String, shape: String)
    case shake
    case tilt(direction: TiltDirection)
    /// 合わせる台に置いたアイテムと写真 ID（どちらも置いた順）
    case combine(items: [String], photos: [String] = [])
    /// カメラで撮った（撮った位置と向き）。写っていた物はエンジンが決める
    case photo(PhotoShot)
    /// 写真を消した
    case deletePhoto(id: String)
    /// そろう絵がそろった（エンジンが撮った写真から起こす）。art はそろう絵の置き場所
    case aligned(art: String)
    /// 持ち物を部屋の物へ使った。item は写真 ID でもよい（M8）
    case use(item: String, target: String)
    /// 声に出した言葉。音声認識の候補を全部渡す（どれかに言葉が入っていれば合う）
    case speak(texts: [String])
    /// AR の画面を見ている間のスマホの位置と向き（M8。1 秒に ★5 回）
    case pose(PoseSample)
    /// 写真の一覧で写真を開いた・拡大した（M8）
    case openPhoto(id: String, zoomed: Bool)
    /// 物・置き場所を見た瞬間（エンジンが pose から起こす。M8）
    case gazeStart(target: String)
    /// 見ていた物・置き場所から目をそらした瞬間（エンジンが pose から起こす。M8）
    case gazeEnd(target: String)
    /// 物・置き場所を見ていない時間が from 秒から to 秒になった（エンジンが pose から起こす。M8）
    case unwatched(target: String, from: Double, to: Double)
    /// 答えを入力した。id は小問・ターン・大謎のどれか
    case answer(id: String, text: String)
    /// ヒントを見た（記録だけ。仕掛けは動かない）
    case hintUsed(question: String)
    case solved(id: String)
    case itemGot(item: String)
    case flagSet(flag: String)
    /// ふしぎな時計を、はじめの時刻から hours 時間進めて合わせた
    case clockSet(target: String, hours: Int)
    /// 道具の時計で、部屋の時刻を hour 時にした
    case roomTimeSet(hour: Int)
    /// 謎カードを開いた（はじめて開いた時刻を覚える）
    case opened(question: String)
    /// 時間がたった。timer のきっかけを確かめる（Engine.hasDueTimer のときだけ送る）
    case tick

    public var kind: String {
        switch self {
        case .start: "start"
        case .tap: "tap"
        case .lookAt: "lookAt"
        case .approach: "approach"
        case .peek: "peek"
        case .rub: "rub"
        case .pinch: "pinch"
        case .trace: "trace"
        case .shake: "shake"
        case .tilt: "tilt"
        case .combine: "combine"
        case .photo: "photo"
        case .deletePhoto: "deletePhoto"
        case .aligned: "aligned"
        case .use: "use"
        case .speak: "speak"
        case .pose: "pose"
        case .openPhoto: "openPhoto"
        case .gazeStart: "gazeStart"
        case .gazeEnd: "gazeEnd"
        case .unwatched: "unwatched"
        case .answer: "answer"
        case .hintUsed: "hintUsed"
        case .solved: "solved"
        case .itemGot: "itemGot"
        case .flagSet: "flagSet"
        case .clockSet: "setClock"
        case .roomTimeSet: "roomTime"
        case .opened: "opened"
        case .tick: "timer"
        }
    }

    /// できごとの対象（置き場所。answer なら小問の ID）
    public var target: String? {
        switch self {
        case .tap(let t), .lookAt(let t, _), .approach(let t, _), .peek(let t),
             .rub(let t, _), .pinch(let t), .trace(let t, _), .use(_, let t), .clockSet(let t, _),
             .gazeStart(let t), .gazeEnd(let t), .unwatched(let t, _, _):
            t
        case .answer(let id, _):
            id
        default:
            nil
        }
    }
}

/// できごとと一緒に渡す、AR が測った今の値。条件（もし）の判定に使う。遊びの状態には保存しない。
public struct Sensors: Equatable, Sendable {
    /// 画面中央がとらえている置き場所
    public var lookingAt: String?
    /// 置き場所 ID → スマホからの距離（m）
    public var distances: [String: Double]
    /// スマホの床からの高さ（m）
    public var phoneHeight: Double?
    /// 遊び始めてからの秒（一時停止は除く）
    public var elapsed: Double?
    /// 詰みのチェック用：視線の条件（見ている・視界の外・この方向）を満たしたとみなす
    public var assumeGaze: Bool

    public init(lookingAt: String? = nil, distances: [String: Double] = [:],
                phoneHeight: Double? = nil, elapsed: Double? = nil, assumeGaze: Bool = false) {
        self.assumeGaze = assumeGaze
        self.lookingAt = lookingAt
        self.distances = distances
        self.phoneHeight = phoneHeight
        self.elapsed = elapsed
    }
}

/// エンジンが返すもの。画面と AR はこれを順に反映する（play-screens.md 3 章）。
public enum Output: Equatable, Sendable {
    /// 仕掛け・ターン・大謎の結果。gimmick はどの仕掛けから出たか（ターンや大謎なら nil）
    case action(Action, gimmick: String?, progress: Double?)
    /// 答えの判定
    case answerJudged(id: String, correct: Bool)
    /// 小問・ターン・大謎が解けた
    case solved(id: String)
    /// アイテムを合わない所に使った（count 回目。limit 回でゲームオーバー）
    case wrongUse(count: Int, limit: Int)
    /// まちがった使い方が多すぎて、ゲームオーバー
    case gameOver
    /// 記憶の途中経過（例：こする 3/8）
    case progress(gimmick: String, current: Int, total: Int)
    /// 連鎖が上限を超えて止めた
    case chainLimitReached
}

public struct EngineResult: Equatable, Sendable {
    public var state: GameState
    public var outputs: [Output]
    /// 記録（なぜ動かなかったか など）
    public var log: [String]

    public var actions: [Action] {
        outputs.compactMap { if case .action(let a, _, _) = $0 { a } else { nil } }
    }
}
