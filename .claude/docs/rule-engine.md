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
| lightChanged | to（dark か bright） | 明るさの推定値がしきい値をまたいだ（ar.md） |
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
| isDark / isBright | — |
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
