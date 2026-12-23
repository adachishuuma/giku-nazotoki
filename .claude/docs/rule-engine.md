# ルールエンジン（仕掛け）

## 考え方

仕掛け 1 つ ＝ 次の 1 文。

> **もし**〈条件〉のとき、**いつ**〈きっかけ〉したら、〈記憶〉を満たせば、**どうなる**〈結果〉。

- 枠は固定。作る人は空欄をメニューから選ぶだけ（AI なしで作れる）。
- 部品は Swift で事前に作り、テストしておく。仕掛けはデータなので、作るたびにコードは増えない。
- エンジンは「今の状態」と「できごと」を受け取り、「新しい状態」と「結果の列」を返すだけの作りにする（画面や AR に直接触らない）。

## 1 つのできごとの処理

1. できごとが 1 つ来る。
2. 仕掛けを定義の順に 1 つずつ見る。
   1. 「1 回だけ」の仕掛けで、もう動いたものは飛ばす。
   2. きっかけが、来たできごとに合うか確かめる。
   3. 条件を全部満たすか確かめる（すべて満たす＝AND。「どれか」は anyOf 条件で表す）。
   4. 記憶があれば記憶を更新し、満たしたか確かめる。
   5. 満たしたら、結果を順に返す。「1 回だけ」なら、動いた印を付ける。
3. 返った結果のうち状態を変えるもの（渡す・取る・旗・解けた など）を、遊びの状態に反映する。
4. 反映によって新しいできごと（解けた・アイテムを手に入れた・旗が立った など）が起きたら、同じ処理をもう一度行う。
   - 連鎖は 16 段まで。超えたら止めて記録に残す。ループは検証で事前に見つける。

## きっかけ（TriggerKind）— いつ

| kind | 引数 | AR 側でのとらえ方 |
|---|---|---|
| start | — | ゲーム開始時 |
| tap | target（置き場所/アイテム） | 仮想の物をタップ |
| lookAt | target, seconds | 画面中央が対象を一定時間とらえた |
| approach | target, distance | スマホが対象に近づいた |
| peek | target | 置き場所の ViewRule を満たした瞬間（覗き込み） |
| rub | target, count | 対象の上を指で往復（1 往復＝1 回） |
| pinch | target | 対象を見ながら 2 本指で広げた |
| trace | target, shape | 指でなぞった形が合った（形の判定は部品内） |
| shake | — | スマホを振った |
| tilt | direction | スマホを傾けた（前後左右・裏返し） |
| combine | items, ordered | 持ち物を合わせる台で合わせた |
| use | item, target | 持ち物を部屋の物へドラッグした |
| answer | question | 答えを入力した（正誤どちらも。correct を条件で見る） |
| solved | question / turn | 小問・ターンが解けた |
| itemGot | item | アイテムを手に入れた |
| flagSet | flag | 旗が立った |
| timer | seconds, from | 開始や別のできごとから一定時間 |

合うかの判定の例：「合わせる」は、順番を問わない設定なら持ち物の組み合わせだけで比べ、順番を問う設定なら置いた順番も比べる。

## 条件（ConditionKind）— もし

| kind | 引数 |
|---|---|
| has | item |
| notHas | item |
| flag | flag, value |
| counter | counter, 比べ方（等しい・等しくない・より小さい・以下・より大きい・以上）, value |
| solved | question / turn |
| lookingAt | target |
| near | target, distance |
| phoneHeight | min, max |
| inTurn | turn |
| elapsed | op, seconds |
| anyOf / not | 条件の列 / 条件 |

## 記憶（MemoryKind）— 何回・どの順で

| kind | 引数 | 満たすとき |
|---|---|---|
| count | n | きっかけが n 回起きた（途中経過を progress として結果に渡せる） |
| sequence | steps（きっかけの列）, resetOnMiss | 決めた順番どおりに起きた |
| hold | seconds | 条件を満たしたまま一定時間 |
| collect | targets | 対象を全部（順不同）起こした |
| slots | slots（場所→アイテム） | 決めた場所に決めたアイテムを全部置いた（はめ込み） |
| pattern | pattern | 入力の並び（例：タップした置き場所の並び）が一致 |
| random | choices | 遊ぶたびに変わる答えを最初に 1 つ選び、それと一致 |

## 結果（ActionKind）— どうなる

| kind | 引数 | 意味 |
|---|---|---|
| show / hide | place, what（item/question/model） | 仮想の物を出す・消す |
| showText | text, place, style（plain/glow/handwritten） | 空間に文字 |
| reveal | text, place | 記憶の progress（0〜1）に合わせて少しずつ現れる |
| magnify | text, place | 虫眼鏡で拡大したときだけ読める文字 |
| give / take | item | 持ち物を渡す・取る |
| setFlag | flag, value | 旗 |
| addCounter | counter, value | 数 |
| solve | question | 小問を解けたことにする（仕掛けの小問の答え確定） |
| openQuestion | question | 謎カードを開く |
| message | text | 画面上部のお知らせ |
| effect | effect（glow/shake/sparkle/open）, place | 見た目の効果 |
| sound | name | 効果音（標準音のみ） |
| haptic | style（light/success/error） | 振動 |
| drawLines | places, close | 置き場所を光る線でつなぐ（大謎の伏線など） |
| nextTurn | — | 次のターンへ |
| clear | — | 脱出成功 |

## 部品を足すとき

1. 上の表に 1 行足す（引数と意味）。作る画面のメニューに出す日本語名と説明文も決める（AI もこの説明を読む）。
2. NazoCore の部品の種類に 1 つ足し、コースのデータから読めるようにする。
3. エンジンの「合うか」「満たすか」「反映する」の各処理に足す。
4. テストを書く：できごとを流して、期待した結果が返るか。
5. AR が必要なきっかけなら、AR 層に「できごとを作る所」を足す。判定のしきい値は ar.md の値を使う。
6. 検証（validator.md）で、引数の ID と範囲を確かめる処理を足す。

## 見本：かけらを合わせて鍵にする

| 枠 | 中身 |
|---|---|
| いつ | 星・月・太陽のかけらを合わせる台で合わせた（順番は問わない） |
| もし | なし |
| 記憶 | なし |
| どうなる | 星・月・太陽のかけらを取る → 星月太陽の鍵を渡す → 「3つのかけらが合わさって鍵になった！」と出す |
| 回数 | 1 回だけ |

## ★仮の決まり（キックオフで決めた。チームで確認する）

資料に書いていなかったので、仮でこう作った（NazoCore/Sources/NazoCore/Engine）。

- **答えの判定はエンジンが行う。** できごと answer（id, 入力）の id は、小問・ターン・大謎のどれでもよい。正解なら解けた印を付け、solved のできごとを起こし、ターンや大謎なら onSolved を動かす。まちがいならミスを 1 増やす。まだ出ていない謎・解けた謎への答えは使わない。
- きっかけ answer に引数 **correct**（なしも可）を足した。true＝正解のときだけ、false＝まちがいのときだけ、なし＝どちらでも。
- 答えられる謎：今と前のターンの小問のうち appearsWhen の旗が立っているもの、今のターン、openQuestion で開いた謎。置き場所のない大謎は openQuestion で開くまで出さない。
- 最後のターンで nextTurn が来たら、currentTurn をなし（大謎の段階）にする。
- **AR の今の値（Sensors）**：見ている置き場所・置き場所までの距離・スマホの高さ・経過時間を、できごとと一緒に渡す。条件の判定に使い、遊びの状態には保存しない。
- use と combine は、持っていないアイテムでは何も起こさない。
- give はもう持っていれば何もしない（itemGot も起きない）。setFlag は、立っていなかった旗を立てたときだけ flagSet を起こす。
- lookAt：AR は見ている秒数を 0.5 秒ごとに送り、決めた秒数以上なら合う。approach：決めた距離以下なら合う。
- rub：AR は 1 往復ごとに、今の指の動きで何往復目かを送る。count の倍数になったときに合う。
- 記憶 count が途中のときは、結果のうち reveal だけを progress 付きで動かす。満たしたら全部の結果を progress 1 で動かす。何度でも動く仕掛けは、満たしたら回数を 0 に戻す。途中経過は Output.progress（例：3/8）でも返す。
- 記憶 sequence は、仕掛けのきっかけの代わりに steps を見る（steps と同じ種類のできごとが、合うか・まちがいか）。collect と pattern は、きっかけの対象を見ず、記憶の側の対象を使う。slots は use のできごとで、置いた場所とアイテムを覚える。hold は Sensors の経過時間で測る。
- ★未決：きっかけ timer の from、記憶 random で何と比べるか。決まるまで、エンジンでは動かさない。

- **明るさの部品はなくした**（2026-12-23、人の指示）：きっかけ lightChanged と条件 isDark・isBright を消した。見本コースの小問D は「壁を 2 秒見つめると文字」（lookAt）に置き換えた。
