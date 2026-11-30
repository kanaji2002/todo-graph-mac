# TodoGraph for macOS

Mac のデスクトップに常駐する Todo リストです。
今日いくつ Todo を消化したかが一目でわかり、その下に過去7日間の消化数を棒グラフで表示します。

## 機能

- **Todo の基本操作**：追加（Enter）／完了・未完了の切り替え／ダブルクリックで編集／ホバーで削除（右クリックメニューも可）
- **今日の消化数**：ヘッダー右側に大きく表示。進捗バー（完了 / 全体）付き。メニューバーのアイコン横にも表示
- **過去7日間のグラフ**：日ごとの消化数を棒グラフで表示（今日は緑）。合計・1日平均も表示
- **デスクトップ常駐**：他のウィンドウの後ろ（デスクトップ上）に表示。全スペースに表示され、Dock には出ません
- 日付が変わると「今日完了」の一覧は自動でリセット（記録はグラフに残ります）
- 完了済みの Todo をリストから消しても、消化数の記録は残ります

メニューバーの ✓ アイコンから：

- ウィジェットの表示／非表示
- 常に最前面に表示（オン／オフ）
- 位置とサイズのリセット
- ログイン時に起動
- データ（JSON）を Finder で表示

ウィジェットの何もない部分をドラッグすると移動、端をドラッグするとサイズ変更できます。

## 必要環境

- macOS 13 Ventura 以降（Swift Charts を使用）
- Xcode または Command Line Tools（`xcode-select --install`）

## ビルドとインストール

```bash
git clone https://github.com/kanaji2002/todo-graph-mac.git
cd todo-graph-mac
./build.sh install   # ビルドして /Applications にコピーし、起動
```

`./build.sh` だけなら `build/TodoGraph.app` を作成します。
開発中は `swift run` でも起動できます。

ログイン時に自動起動したい場合は、`/Applications` に入れたあとメニューバーの「ログイン時に起動」をオンにしてください。

## データ

Todo は JSON で保存されます。

```
~/Library/Application Support/TodoGraph/todos.json
```

```json
[
  {
    "archived" : false,
    "completedAt" : "2026-11-30T09:12:00Z",
    "createdAt" : "2026-11-30T08:00:00Z",
    "id" : "6F1C...",
    "title" : "KU課題"
  }
]
```

- `completedAt`：完了日時（未完了なら項目なし）。グラフの集計に使います
- `archived`：完了後にリストから外したもの（集計には含まれます）

## 構成

```
Package.swift
Resources/Info.plist          # LSUIElement=true（Dock 非表示）
Sources/TodoGraph/
  App.swift                   # 起動処理・デスクトップ常駐ウィンドウ・メニューバー
  ContentView.swift           # 画面（ヘッダー / リスト / 入力欄 / 7日間グラフ）
  TodoStore.swift             # データモデル・JSON 保存・日別集計
build.sh                      # .app バンドル作成
```
