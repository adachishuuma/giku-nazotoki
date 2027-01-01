# コードの地図 — どのファイルが何を動かしているか

フォルダの中のファイルが、それぞれ何をしていて、どうつながっているかをまとめる。
仕組みの決まり（データの形・部品の一覧など）は、ほかの資料（data-model.md、rule-engine.md など）を見ること。

## 全体の形

アプリは 2 つに分かれている。

```
謎解き/
├── NazoAR.xcodeproj   … Xcode のプロジェクト（アプリの設定）
├── NazoAR/            … iPhone アプリ本体（画面・AR・保存）
└── NazoCore/          … 頭脳の部分（データ・ルールエンジン・答え判定・検証）
                          画面も AR も使わないので、Mac だけでテストできる
```

```
        ┌──────────── NazoAR（iPhone アプリ） ────────────┐
        │                                                 │
 指で操作 → 画面（SwiftUI） ⇄ 画面の係（ViewModel） ⇄ AR（ARController）← カメラ・動き
        │                      │        │                 │
        │                      │        └→ 保存（CourseStore）→ iPhone の中のファイル
        └──────────────────────┼──────────────────────────┘
                               ↓
                 NazoCore（ルールエンジン・答え判定・検証）
```

- **画面**は、見た目と指の操作だけを担当する。
- **画面の係**（`PlayViewModel` / `EditorModel`）が、画面・AR・エンジン・保存をつなぐ。
- **AR** は「何が起きたか（見つめた、近づいた、など）」を見つけて知らせるだけで、判定はしない。
- **NazoCore** が「その結果どうなるか」を決める。

---

## 1. アプリの入口

| ファイル | 何をしているか |
|---|---|
| `NazoAR/NazoARApp.swift` | アプリが起動したときに最初に動く。<br>・最初の画面（コースの一覧 `CourseListView`）を出す<br>・「遊ぶ」を押したら遊ぶ画面を全画面で出し、「作る」を押したら作る画面へ進む<br>・作る画面の中の行き先（ターン・小問・仕掛け・置く画面など）をまとめて登録している<br>・キーボードを閉じる仕組みを入れる<br>・確認用の起動オプション（`-NazoDemoPlay` など）もここ |

## 2. 遊ぶ画面（`NazoAR/Play/`）

| ファイル | 何をしているか |
|---|---|
| `PlayViewModel.swift` | **遊ぶ画面の係（中心）**。<br>・AR から届いたできごとを NazoCore のエンジンに渡し、返ってきた結果（カードを出す、アイテムを渡す、など）を画面と AR に反映する<br>・答えを送る、ヒントを開く、持ち物を使う<br>・タイマー、進み具合の保存と再開<br>・閉じたあとに動き続けないよう止める（`stopped`） |
| `PlayRootView.swift` | **遊んでいる間のメイン画面**。カメラの映像の上に、上の帯（時間・進み具合）、下のボタン（持ち物・地図・こたえ・ノート・ヒント・メニュー）、照準、正解の演出、お知らせを重ねる。「閉じる」の処理（`close()`）もここ |
| `PlaySheets.swift` | 下から出てくる画面。謎のカード（答えを入れる）、ヒント、メモ、持ち物、一時停止メニュー |
| `TimeViews.swift` | 時間の仕掛けの画面。部屋の時間に合わせた色、ふしぎな時計（針を回す）、部屋の時間を変える画面と札、じわじわ手がかりと早わざの星 |
| `PlayFullScreens.swift` | 全画面で出る画面。はじめる前、カメラが使えないとき、クリア、時間切れ |
| `TurnSheetView.swift` | ターンの問題用紙（マスに書く）と、答えを入れる所（叫んで答える謎では出さない）。DEBUG の撮影の見本では、答えの欄に自動で文字を入れる（DemoTyping） |
| `VoiceListener.swift` | 拡声器を持っている間だけ、マイクの声を文字にする。許可の確認、聞き取りのやり直し、マイクの開け閉め。言葉が合うかは NazoCore の `SpokenWords` が決める |
| `PaperToolBar.swift` | 開いている紙の下の［持ち物を見る］。紙を閉じずに拡声器を使う・メモを読む |
| `CombineTable.swift` | 合わせる台。写真・アイテムを指でドラッグして並べ、写真どうしはくっつく。左から並んだ順で合わせる |
| `CameraViews.swift` | カメラ（画面17〜20）。写る範囲の枠・シャッターの光・カメラの操作バー・写真の一覧と拡大・そろった瞬間。持ち物のシートの［写真］タブと合わせる台の写真は `PlaySheets.swift` |

## 3. 作る画面（`NazoAR/Make/`）

作る画面は 2 段階になっている。

```
はじめて作るとき：ウィザード（手順に沿って 1 ページずつ）
        ↓ 最後に「完成！」
それ以降：編集画面（気になる所だけ直す）
```

どちらを出すかは `CourseMakeView` が決める（`setup.done` という印のファイルがあるかどうか）。

| ファイル | 何をしているか |
|---|---|
| `EditorModel.swift` | **作る画面の係**。作っている途中のコースを持ち、変更を保存する。小問や置き場所を足す・消す、ターンや小問の数を変える。作る画面の中の行き先の一覧（`EditRoute`）もここ |
| `CreationWizardView.swift` | **ウィザード本体**。ページの順番（はじめに → コースの情報 → 小問を考える → 部屋に置く → 答えをつなぐ → 大謎 → 大謎を置く → 部屋の地図 → 確認）と、各ページの入力欄。中身を入れたり置いたりしないと「次へ」が押せない |
| `WizardParts.swift` | ウィザードの部品。<br>・上の**コース全体の地図**（今どこを作っているか）<br>・「このページでやること」の説明カード<br>・最初のページ（コースの形の図、かんたん／ふつうの選択）<br>・「？」で開く用語の説明 |
| `CreationGuide.swift` | 「考えた／置いた」などの進み具合を調べる計算と、それを表示する小さな部品（チップ、進み具合の見出し） |
| `CourseEditorView.swift` | **完成後の編集画面**（ターン・小問・大謎の一覧、試しに遊ぶ）。コースの情報（題名・時間）の画面もここ |
| `TurnEditView.swift` | ターン・小問・大謎それぞれの編集画面 |
| `TimeSection.swift` | 時間の仕掛けの設定（時計の時刻と変わるもの・じわじわ手がかり） |
| `RoomTimeSection.swift` | 「時間で変わる部屋」の設定（時刻か時代か・時間で姿が変わる物の表・昔にしたことが残る変化・時間で変わる持ち物） |
| `GimmickEditView.swift` | 仕掛け（もし・いつ・どうなる）の編集画面と、部品を選んで中身を決める画面。「▶︎ 試す」で仕掛けを試せる |
| `CourseMovie.swift` | 作り方ムービー（全体の形を 8 場面で見せる。範囲を指定してページごとの場面だけも流せる。各場面は「作る画面で→遊ぶと」の 2 段。movie_*.mp4/.mov があれば実写に差しかえ）と、そのボタン（CourseMovieButton・ページ用の PageMovieButton）。例の札（ExampleText）・「このページでやること」（PageExplainBox）・画面の入れ替え（replaceRoute）もここ |
| `MovieDemo.swift` | 開発用（DEBUG だけ）：起動の引数 `-NazoMovie <場面>` で、撮影用のコースを開いて文字を自動で入れていく。シミュレーターで作り方ムービーの「あなたが作る」映像を撮るため。`DemoScrollable` は書く欄まで画面を動かす（リリース版では何もしない） |
| `MakeTutorial.swift` | 作り方の練習：1 か所だけ光らせる覆い（`SpotlightOverlay`）と、光らせる所の印（`.tutorialSpot`・`TutorialSpots`）。どのページでどこを光らせるかは `CreationWizardView.tutorialStep` |
| `DemoRoom.swift` | 開発用（DEBUG だけ）：撮影の見本で、カメラの代わりに映す 3D の部屋（SceneKit）。部屋を見回す・机まで歩いて置く・光に近づく、のカメラの動き |
| `Movies/`（フォルダ） | 作り方ムービーの映像 10 本（movie_make_*.mp4・movie_room / solve / paper / finale.mp4・はじめから遊ぶ movie_overview_play.mp4）。シミュレーターで自動の見本（-NazoMovie、はじめから遊ぶのは full）を撮って縮めたもの。movie_overview_play は手順の名前の帯を入れてある |
| `ThingEditView.swift` / `PhotoFilterEditor.swift` | 物をつくる画面（M8）／写真の絞り込みを決める画面（M8） |
| `PlacementView.swift` | **AR で部屋に置く画面**。今のスマホの位置に置く（真ん中の照準は出さず、下に「このスマホの位置に置きます」の目印）。「ここに置く」で置く。部屋の地図の保存もここ |
| `ValidationView.swift` | 検証の結果（詰み・矛盾のチェック）を一覧で見せる |
| `TurnSheetSection.swift` | ターンの問題用紙の、できあがりの見本（紙に書く文の欄はなくした） |
| `LetterShapeGuide.swift` | 光を結んだ線の形（N など）を答えにするときの、小問の置き方の見本 |
| `SpokenAnswerSection.swift` | 「拡声器で叫んで答える」のスイッチ。小問・ターンの答え・大謎で同じ部品を使う |
| `AlignSetupView.swift` | **そろう絵の設置**（カメラ）。視点を決める → 文字か絵を選ぶ → 破片の数・奥行き・広さ → 確かめる。編集画面の「部屋」から開く |

## 4. AR（`NazoAR/AR/`）

| ファイル | 何をしているか |
|---|---|
| `ARController.swift` | **AR の中心**。<br>・カメラと位置の追跡を動かす<br>・置き場所（アンカー）を置く・消す・部屋の地図で位置を合わせる<br>・遊ぶとき：見つめた・近づいた・覗いたなどのできごとを見つけて、遊ぶ画面の係に知らせる<br>・作るとき：置き場所の目印と、置く場所の黄色の輪を出す<br>・判定の基準の値（★仮）もここにある<br>・カメラ：撮った位置と向き（`currentShot`）、AR 画面を画像にする（`snapshot`）、そろう絵の視点を置く・破片を出す（`syncAlign`。置き方は NazoCore の `PhotoMath.pieces`） |
| `VirtualRoom.swift` | 遊び方の練習の仮想の部屋（RealityKit）。壁・家具・明かり・目の高さと視野。`ARController.startVirtual` / `stopVirtual` でカメラの代わりに出し、スマホの傾きと指のドラッグで見回す |
| `ARContainerView.swift` | AR のカメラ映像を SwiftUI の画面に埋め込むための橋渡し |
| `EntityFactory.swift` | AR の中に出す物の見た目を作る（謎カードの板、模型、持ち物、空中の文字、線、置き場所の目印、黄色の輪など） |

## 5. 保存（`NazoAR/Storage/`）

| ファイル | 何をしているか |
|---|---|
| `CourseStore.swift` | iPhone の中にコースを保存・読み込みする。コースごとのフォルダに次のファイルを置く。<br>・`course.json`（コースの中身）<br>・`save.json`（遊んでいる途中の進み具合）<br>・`room.worldmap`（部屋の地図）と写真<br>・`setup.done`（ウィザードを終えた印）<br>・`photos/`（撮った写真）と `align/`（そろう絵の画像）<br>見本のコース（と見本 2「写真に残された手がかり」）を最初に入れるのもここ |

## 6. 共通（`NazoAR/Shared/`）

| ファイル | 何をしているか |
|---|---|
| `AnswerGrid.swift` | 問題用紙のマス（`AnswerGrid`）と、上下の文が付いた紙（`TurnSheetPaper`）。遊ぶ画面と作る画面の見本で使う |
| `PlayStyle.swift` | 色・ボタンの形など、見た目の共通の決まり |
| `RulesView.swift` | 遊び方・ルールの画面（`RulesView`）と、それを開くボタン（`RulesButton`）。一覧の行を左スワイプして出す「削除」（`swipeToDelete`）もここ |
| `KeyboardDismisser.swift` | 入力欄の外をタップしたらキーボードを閉じる |

---

## 7. NazoCore（`NazoCore/Sources/NazoCore/`）

画面も AR も使わない、頭脳の部分。

| ファイル | 何をしているか |
|---|---|
| `Model/Course.swift` | コースのデータの形（コース・ターン・小問・大謎・置き場所・持ち物） |
| `Model/Gimmick.swift` | 仕掛けのデータの形と、部品（きっかけ・条件・記憶・結果）の種類 |
| `Model/TimeGimmick.swift` | 時間の仕掛けの決まり（ふしぎな時計・じわじわ手がかり・早わざの星） |
| `Model/RoomTime.swift` | 部屋の時間の決まり（時刻と時代・時間で姿が変わる物・過去にしたことが残る変化・時間で変わる持ち物） |
| `Model/GameState.swift` | 遊んでいる途中の状態（解いた謎、持ち物、記憶など） |
| `Model/PartCatalog.swift` | 部品の一覧と説明。作る画面の部品選びはこれを見て作られる |
| `Model/Tutorial.swift` | 遊び方の練習用のコース（`Course.playTutorial()`、id は `tutorial-play`）。テストは `TutorialTests` |
| `Model/CourseIO.swift` | コースを JSON に書く・読む |
| `Model/Camera.swift` | カメラ：写真の記録（`PhotoRecord`）・撮った位置と向き（`PhotoShot`）・そろう絵（`AlignArt`）と、写っていたか・視点から撮ったか・破片の置き方の計算（`PhotoMath`） |
| `Engine/Engine.swift` | **ルールエンジン**。できごとと今の状態を受け取り、仕掛けを調べて「どうなるか」を返す |
| `Engine/Event.swift` | エンジンに渡すできごと（見つめた・タップした・答えた…）と、返す結果の形 |
| `Answers/Answers.swift` | 答えの判定（ひらがな・カタカナ・空白の違いを吸収する）と、文字の取り出し |
| `Answers/AnswerSheet.swift` | 問題用紙のマスの並び（取り出す文字が矢印の行にそろうように列をずらす） |
| `Answers/SpokenWords.swift` | 声で唱えた言葉の比べ方（読み・漢字・聞きまちがいのゆれを吸収する） |
| `Validation/Validator.swift` | **検証**。詰み（先に進めなくなる）や矛盾がないかを調べる |
| `Validation/GimmickTester.swift` | 作る画面の「▶︎ 試す」で、仕掛けを 1 つだけ動かしてみる |
| `Resources/sample-course.json` | 見本のコース |
| `Resources/sample-camera.json` | 見本 2「写真に残された手がかり」（カメラ） |
| `NazoCore/Tests/` | NazoCore のテスト（Mac で `swift test` で動く） |

---

## 例：遊んでいるときの流れ

「窓の横の壁を 2 秒見つめると、文字が光る」場合：

```
1. ARController        カメラが壁の置き場所を 2 秒見ていることに気付く
                        → 「lookAt（見つめた）」のできごとを作る
2. PlayViewModel       できごとを受け取り、エンジンに渡す
3. Engine（NazoCore）   仕掛けを調べる → 「きいろを光らせて、メッセージを出す」と返す
4. PlayViewModel       結果を受け取り、状態を保存する
5. ARController        壁に光を出す
   PlayRootView        画面にメッセージを出す
```

## 例：作るときの流れ

```
1. CreationWizardView  小問のページで問題と答えを入れる → EditorModel がコースを書き換える
2. PlacementView       「ここに置く」→ ARController が部屋に置き場所（アンカー）を置く
3. EditorModel         CourseStore を通して course.json に保存する
4. Validator           確認のページで詰み・矛盾を調べる → 遊べるなら「完成！」
5. CourseStore         setup.done を作る → 次からは編集画面（CourseEditorView）が開く
```
