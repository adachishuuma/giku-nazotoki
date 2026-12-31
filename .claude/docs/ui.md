# UI（画面）のコード案内

画面のコードが、どのファイルにあって、どうつながっているかをまとめる。
画面の設計（何をどこに置くか、文言）は screens.md と play-screens.md を見ること。この資料は「コードのどこを触ればよいか」を書く。

## UI の決まり

- UI は SwiftUI で作る。画面の文言は日本語、コードの名前は英語。
- 画面は**見た目と指の操作だけ**を担当する。中身の処理（答えの判定、仕掛け、保存）は画面に書かない。
  - 遊ぶ画面の処理 → `PlayViewModel`（遊ぶ画面の係）
  - 作る画面の処理 → `EditorModel`（作る画面の係）
  - 判定・検証 → NazoCore
- 色・文字の大きさ・角の丸みは `PlayStyle` の値を使う（直接数字を書かない）。
- 押せる所は 44pt 以上の大きさにする（`PlayStyle.minTap`）。

## UI のファイル一覧

```
NazoAR/
├── NazoARApp.swift          最初のコース一覧、画面の行き先の登録
├── Play/                    遊ぶ画面
│   ├── PlayRootView.swift      遊んでいる間のメイン画面
│   ├── PlaySheets.swift        下から出る画面
│   ├── TimeViews.swift         時計・じわじわ手がかり・部屋の時間を変える画面
│   ├── PlayFullScreens.swift   全画面
│   └── PlayViewModel.swift     （UI ではない：遊ぶ画面の係）
├── Make/                    作る画面
│   ├── CreationWizardView.swift  手順に沿って作るウィザード
│   ├── WizardParts.swift         ウィザードの部品
│   ├── CreationGuide.swift       進み具合の表示の部品
│   ├── CourseEditorView.swift    完成後の編集画面
│   ├── TurnEditView.swift        ターン・小問・大謎の編集
│   ├── GimmickEditView.swift     仕掛けの編集
│   ├── TimeSection.swift         時計・じわじわ手がかりの設定
│   ├── RoomTimeSection.swift     「時間で変わる部屋」（時刻・時代・物の姿の表・持ち物の変化）
│   ├── PlacementView.swift       AR で部屋に置く
│   ├── ValidationView.swift      検証の結果
│   └── EditorModel.swift         （UI ではない：作る画面の係）
└── Shared/
    ├── PlayStyle.swift        見た目の共通の決まり
    ├── RulesView.swift        遊び方・ルールの画面とボタン、左スワイプの「削除」（朝陽）
    └── KeyboardDismisser.swift  外をタップしてキーボードを閉じる
```

---

## 画面のつながり

```
コース一覧（NazoARApp.swift / CourseListView）
 │
 ├─「▶︎ 遊ぶ」→ 全画面で 遊ぶ画面（PlayRootView）
 │                 閉じると一覧に戻る（onExit で playing = nil）
 │
 └─「✏️ 作る」→ CourseMakeView（CourseEditorView.swift）
                  │
                  ├─ はじめて作る（setup.done が無い）→ ウィザード（CreationWizardView）
                  │                                      最後の「完成！」で setup.done を作る
                  │
                  └─ 完成したあと（setup.done がある）→ 編集画面（CourseEditorView）
```

### 作る画面の中の行き先

作る画面の中の移動は、すべて `EditRoute`（EditorModel.swift）で決まっている。
行き先は **NazoARApp.swift の一番上（ルート）にまとめて登録**していて、`EditDestination`（CourseEditorView.swift）が `EditRoute` から画面を選ぶ。

| EditRoute | 開く画面 |
|---|---|
| `.prop(id)` | 時間で姿が変わる物 `PropEditView` |
| `.itemChange(id)` | 時間で変わる持ち物 `ItemChangeEditView` |
| `.courseInfo` | コースの情報（題名・時間）`CourseInfoView` |
| `.turn(id)` | ターンの編集 `TurnEditView` |
| `.question(id)` | 小問の編集 `QuestionEditView` |
| `.finale` | 大謎の編集 `FinaleEditView` |
| `.gimmick(id)` | 仕掛けの編集 `GimmickEditView` |
| `.placement(id)` | AR で部屋に置く `PlacementView` |
| `.validation` | 検証の結果 `ValidationView` |

> **注意**：新しい画面を足すときは、`EditRoute` に 1 つ足し、`EditDestination` の switch に 1 行足す。
> 画面の途中で `.navigationDestination` を書かない（行き先が見つからず、画面が固まったように見える不具合が前にあった）。

---

## 遊ぶ画面（`Play/`）

### 状態と画面の対応

遊ぶ画面は、`PlayViewModel` の `phase`（いまの段階）と `sheet`（いま出している下の画面）で、出す画面が決まる。

| phase | 出る画面 | ファイル |
|---|---|---|
| `start` | はじめる前 `StartView` | PlayFullScreens.swift |
| `aligning` / `alignFailed` | 部屋の位置合わせ中 `AlignOverlay` | PlayRootView.swift |
| `playing` | 遊んでいる画面 | PlayRootView.swift |
| `paused` | 一時停止（メニュー） | PlaySheets.swift |
| `cleared` | クリア `ClearView` | PlayFullScreens.swift |
| `timeUp` | 時間切れ `TimeUpView` | PlayFullScreens.swift |

| sheet | 出る画面（PlaySheets.swift） |
|---|---|
| `question(id)` | 謎のカード `QuestionSheet`（答えを入れる） |
| `hint(id)` | ヒント `HintSheet` |
| `memo` | メモ `MemoSheet` |
| `inventory` | 持ち物 `InventorySheet` |
| `pause` | 一時停止 `PauseSheet` |

### 遊んでいる画面の部品（PlayRootView.swift）

```
┌──────────────────────────┐
│ PlayHUD（ターン・時間・進み具合） │ ← 上の帯
│                          │
│        Crosshair（照準）       │ ← カメラ映像（ARContainerView）の上に重ねる
│     CorrectOverlay（正解の演出） │
│     BannerView（お知らせ）      │
│                          │
│ HeldItemBar（手に持っている物）  │
│ PlayActionBar（持ち物・地図・    │ ← 下のボタン
│   こたえ・ノート・ヒント・メニュー）│
└──────────────────────────┘
```

| 部品 | 役割 |
|---|---|
| `PlayHUD` | 上の帯。いまのターン、状態の札、解いた小問の印、残り時間 |
| `PlayActionBar` | 下のボタン |
| `HeldItemBar` | 持ち物を手に持っているときの表示 |
| `Crosshair` | 画面の真ん中の照準 |
| `Magnifier` | 拡大鏡 |
| `CorrectOverlay` | 正解したときの演出 |
| `BannerView` | 上から出る短いお知らせ |
| `AlignOverlay` | 部屋の位置合わせ中の表示 |
| `TrialBoardView` | 試しに遊ぶときの、確認用の板 |

### 閉じる

「閉じる」はすべて `PlayRootView` の `close()` を通す。

1. `vm.stop()` で遊ぶ処理を止める（止めたあとに再開しないよう `stopped` を立てる）
2. 下の画面が出ていれば先に閉じる
3. `onExit`（NazoARApp.swift から渡される）で全画面を閉じる

---

## 作る画面（`Make/`）

### ウィザード（CreationWizardView.swift）

```
┌──────────────────────────┐
│ 見出し（今やること・どの謎か）    │
│ PageExplainBox（このページでやること・例）│ ← CourseMovie.swift
├──────────────────────────┤
│ ページの中身（入力欄・AR）        │
├──────────────────────────┤
│ ← 戻る          次へ →        │ ← 終わらないと「次へ」は押せない
└──────────────────────────┘
右上：作り方ムービー・全体を見る・くわしい説明（？）
```

- はじめて作る人には、最初に作り方ムービー（`CourseMovieView`）を 1 回出す（`seenCourseMovie`）。
- 「戻る」は、来たページの順に戻る（`history`）。
- 小問・大謎は 1 ページ（`.question(id, .prompt)`）：問題・答えの種類（ことば／数字）・正解・ヒント・「もっと工夫する」（出し方・メモ・名前）。

| ページ | 中身 | 「次へ」が押せる条件 |
|---|---|---|
| `intro` | ムービーのボタン、おまかせ（宝さがし）／自分で作る、大きさ `IntroPage` | 選んだ |
| `title`・`story` | コースの名前・物語 | 名前（「新しいコース」以外）と物語を入れた |
| `turnWord` | キーワードを決める。ことばの小問の数をそろえる。数字の小問も足せる `WizardTurnWordForm` | 決めた |
| `question` | 小問の問題・答えの種類・正解 `WizardQuestionStep` | 問題と正解を書いた（キーワードの文字が入っている） |
| `place` | 小問を部屋に置く `PlacementView` | 置いた |
| `join` | 答えの文字をつないで、キーワードを作る `WizardJoinForm` | 正しくつながった |
| `turnAnswer` | 問題用紙（この画面で作るもの → 紙の見本 → 紙の文 → ターンの答え）`WizardTurnAnswerForm` | ターンの答えを入れた |
| `finale` | 大謎 | 問題と正解を書いた |
| `finalePlace` | 大謎を部屋に置く | 置いた |
| `map` | 部屋の地図を保存する | 保存した |
| `check` | 検証の結果 `ValidationView` | 遊べる状態になった → 「完成！」 |

「次へ」が押せるかどうかは `isDone`、見出しは `headline`、「このページでやること」の文は WizardParts.swift の `PageHelp` で決めている。

### ウィザードの部品（WizardParts.swift）

| 部品 | 役割 |
|---|---|
| `CourseMapBar` | 上の地図。今いるページは金色、終わったページは緑。終わっていない最初のページまでタップで飛べる |
| `PageHelp` | 「このページでやること」の文と例（表示は CourseMovie.swift の `PageExplainBox`） |
| `IntroPage` | 最初のページ。コースの形と大きさを選ぶ |
| `CourseShapeDiagram` | コースの形の図（ターン → 小問 → 大謎） |
| `GlossarySheet` | 右上の「？」で開く用語の説明 |

### 進み具合の部品（CreationGuide.swift）

| 部品 | 役割 |
|---|---|
| `CreationGuide` | 「考えた／置いた」を調べる計算（UI ではない） |
| `StatusChip` | 「考えた」「置いた」の小さな札 |
| `QuestionProgressHeader` | 小問の編集画面の上の、進み具合の見出し |
| `GuideSection` | 手順の一覧 |

### 完成後の編集画面

| ファイル | 画面 |
|---|---|
| CourseEditorView.swift | 上に「次にやること」。下は「謎」（直す所・ターン・大謎）「部屋」（置く・そろう絵・物・メモ・時間）「設定」（名前・チェック・くわしい設定・ムービー）のタブ |
| TurnEditView.swift | ターン・小問・大謎の編集。① 問題 ② 正解（答えの種類）③ ヒント ④ 置く所、工夫は「もっと工夫する」にたたむ。「次の謎へ」は画面を入れ替える（`replaceRoute`） |
| GimmickEditView.swift | 仕掛けの「もし・いつ・どうなる」。作る画面からは開かない（仕掛けの組み立てはなくした）。部品の中身の `PartEditorView` は、大謎の「解けたとき」などで使う |

### AR で置く画面（PlacementView.swift）

- 上に「いま置いている場所」のカード（何の謎を置くか）
- カメラの上に黄色の輪（置く場所の目安）
- 状態の表示：「置いてあります」／「まだ置いていません」、「面を探しています…」
- 「ここに置く」（置いたあとは「ここに置き直す」）
- 部屋の地図の保存（`mapOnly` のとき）

AR の処理そのものは `ARController` にある。PlacementView は ARController に「作るモードにして」「ここに置いて」と頼むだけ。

---

## 見た目の決まり（Shared/PlayStyle.swift）

| 名前 | 値 | 使う所 |
|---|---|---|
| `PlayStyle.blue` | #004E97 | 主なボタン |
| `PlayStyle.gold` | #F4A900 | 今いる所、目立たせたい所 |
| `PlayStyle.green` | #1F9A5A | できた・正解 |
| `PlayStyle.red` | #D64545 | まちがい・足りない所 |
| `PlayStyle.glow` | #FFE27A | 光る文字 |
| `PlayStyle.title` | 22pt 太字 | 見出し |
| `PlayStyle.body` | 15pt | 本文 |
| `PlayStyle.small` | 12pt | 小さい説明 |
| `PlayStyle.minTap` | 44pt | 押せる所の最小の大きさ |

共通の部品：

- `PrimaryButtonStyle`：青い大きなボタン（`.buttonStyle(PrimaryButtonStyle())`）
- `Badge`：黒い半透明の札

---

## よくある変更と、触るファイル

| やりたいこと | 触るファイル |
|---|---|
| 色・文字の大きさを変える | Shared/PlayStyle.swift |
| 遊び方・ルールの文を変える | Shared/RulesView.swift |
| 一覧の行を左スワイプで消せるようにする | Shared/RulesView.swift の `swipeToDelete`（`List` の行に付ける。消す前に必ず確かめる） |
| 遊ぶ画面のボタンを足す・並べ替える | Play/PlayRootView.swift（`PlayActionBar`） |
| 謎のカードの見た目を変える | Play/PlaySheets.swift（`QuestionSheet`） |
| クリア・時間切れの画面を変える | Play/PlayFullScreens.swift |
| ウィザードのページを足す・順番を変える | Make/CreationWizardView.swift（`WizardPage` と `isDone`） |
| 「このページでやること」の文を変える | Make/WizardParts.swift（`ExplainCard`） |
| 用語の説明を変える | Make/WizardParts.swift（`GlossarySheet`） |
| 作る画面に新しい画面を足す | Make/EditorModel.swift（`EditRoute`）＋ CourseEditorView.swift（`EditDestination`） |
| カメラの画面（シャッター・写真の一覧・そろった瞬間）を変える | Play/CameraViews.swift。写真タブと合わせる台は Play/PlaySheets.swift（`InventorySheet`） |
| そろう絵の設置の画面を変える | Make/AlignSetupView.swift |
| コース一覧を変える | NazoARApp.swift（`CourseListView`） |

ボタンを押したときの**動き**（答えの判定、保存など）を変えるときは、画面のファイルではなく `PlayViewModel` / `EditorModel` を触る。

---

## 画面の確認のしかた

画面はシミュレーターで確認できる（AR の部分は実機だけ）。
Xcode の Scheme → Edit Scheme → Run → Arguments に次を入れて起動すると、その画面からすぐ始まる。

| 起動の引数 | 開く画面 |
|---|---|
| `-NazoDemoPlay` | 最初のコースを試しモードで遊ぶ |
| `-NazoDemoEdit` | 最初のコースの作る画面 |
| `-NazoDemoNew` | 新しいコースのウィザード |
| `-NazoDemoGimmick` | 新しいコースの仕掛けの編集画面 |

Xcode のプレビュー（`#Preview`）は今は用意していない。
