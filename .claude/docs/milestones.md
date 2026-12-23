# 作る順番と完了条件

上から順に進める。各段階の完了条件を満たしたら、このファイルの □ を ■ にし、分かったことを 1〜2 行書き足す。

## M0 準備（人が行う）

- □ Xcode で App プロジェクト NazoAR（SwiftUI、iOS 17）を作る
- □ NazoCore を Swift Package として作り、アプリにローカルで追加する
- □ Info.plist にカメラの使用理由を書く
- □ 実機（iPhone）でビルドして起動できる

## M1 データ（NazoCore）

- □ data-model.md の型を Codable で作る
- □ sample-course.md の見本コースをデータにし、読み書きしても内容が変わらない（テスト）
- □ answers.md の normalize と文字の取り出し（テスト）

## M2 エンジン（NazoCore）

- □ rule-engine.md の処理の流れ（連鎖・once・深さ上限）
- □ 部品：まず tap answer solved lightChanged rub combine use itemGot / 条件 isDark has flag solved / 記憶 count / 結果 show hide showText reveal give take setFlag solve message nextTurn clear
- □ 見本コースを、できごとを手で流してクリアまで進めるテスト
- □ 残りの部品を足す（優先：peek lookAt pinch sequence collect slots drawLines magnify）

## M3 AR（アプリ）

- □ ARView を出し、位置合わせのコーチングを表示
- □ 置く 3 方式＋微調整、アンカーの名前で置き場所と結ぶ
- □ ワールドマップの保存・読み込み・位置合わせ
- □ できごとを作ってエンジンへ渡し、結果を AR に反映（tap・lightChanged・rub から）
- □ 覗き（ViewRule）と平面の隠し板

## M4 画面

遊ぶ画面は play-screens.md の「9. 実装の順番」に従う。1 画面作り終えるごとに、play-screens.md 5 章のその画面の「確認すること」を人に頼む。


- □ 遊ぶ：1〜5（スタート・位置合わせ・探す・謎カード・正解）
- □ 遊ぶ：10〜13（持ち物・使う・ヒント・メモ）
- □ 遊ぶ：6〜9、14、15（仕掛けの見た目・大謎・クリア）
- □ 作る：A〜D（流れ図・ターン・仕掛けカード・設置）

## M5 検証

- □ validator.md のエラー（ID・範囲・つなぎ方・ループ）
- □ 詰みのチェック
- □ 作る画面 E（検証結果）と、保存前の自動チェック

## M6 AI（任意）

- □ ai.md の「文で書く」から

## デモで見せる流れ（ハッカソン発表用）

1. 作る人が部屋に謎カードを 4 枚置く（机の上・本棚・壁・机の下）
2. 仕掛けカードを穴埋めで 1 つ作り「試す」
3. スマホを渡し、遊ぶ人が探して解き、電気を消して壁の文字を見つける
4. 答えをつないで「うえみろ」→ 天井 → 大謎 → 脱出
