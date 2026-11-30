# TodoGraph for macOS

![TodoGraph — Get things done. See it every day.](docs/hero.png)

## What is this?

**TodoGraph** is a lightweight to-do list that lives right on your Mac desktop, like a widget.
It keeps all the basics of a normal to-do app, and adds one thing most of them lack:
**it shows how many tasks you actually finished — today, and over the past week.**

- **Today's progress at a glance** – the header shows the number of remaining tasks on the left and the number of tasks you completed today on the right (big green number), with a progress bar for the day.
- **7-day history chart** – below the list, a bar chart shows how many tasks you completed on each of the last 7 days (today in green), along with the weekly total and daily average.
- **Pomodoro timer (25 / 5 min)** – a compact timer under the header with only two choices: 25 minutes to focus or 5 minutes to rest. When a 25-minute session ends, a video of your choice plays (by default the first video in `~/Desktop/todo-list-pic`), and the timer switches to the 5-minute break. The remaining time is also shown in the menu bar while it runs.
- **Simple to-do management** – add a task with Enter, click the circle to complete it, double-click to rename, hover (or right-click) to delete.
- **Daily reset, permanent history** – tasks you finished today are listed under "今日完了" (Done today) and drop off the list automatically when the date changes, but they keep counting in the chart. Removing a completed task from the list does not erase it from your stats.
- **Stays on the desktop** – the widget sits behind your other windows on every Space, has no Dock icon, and can be moved and resized freely. A menu-bar icon (with today's count) lets you hide/show it, pin it on top, reset its position, launch it at login, or open the data file.
- **Plain JSON storage** – all data is saved locally to `~/Library/Application Support/TodoGraph/todos.json`. No account, no cloud.

Built with SwiftUI + Swift Charts. Requires macOS 13 Ventura or later.

```bash
git clone https://github.com/kanaji2002/todo-graph-mac.git
cd todo-graph-mac
./build.sh install   # builds TodoGraph.app, copies it to /Applications and launches it
```

<p align="center">
  <img src="docs/widgets.png" alt="TodoGraph widgets: all done (left) and in progress (right)" width="560">
</p>

> The past-week bars in these images are sample data for illustration.

---

## 日本語

Mac のデスクトップに常駐する Todo リストです。
今日いくつ Todo を消化したかが一目でわかり、その下に過去7日間の消化数を棒グラフで表示します。

### 機能

- **Todo の基本操作**：追加（Enter）／完了・未完了の切り替え／ダブルクリックで編集／ホバーで削除（右クリックメニューも可）
- **ポモドーロタイマー**：ヘッダーの下に表示。選べるのは **25分（集中）と5分（休憩）のみ**。▶で開始／一時停止、↺でリセット
  - 25分終わると `~/Desktop/todo-list-pic` の動画を再生（再生が終わると自動で閉じます）。その後、5分休憩が選ばれた状態になります（自動では始まりません）
  - 5分終わると通知音が鳴り、25分が選ばれた状態に戻ります
  - 実行中はメニューバーにも残り時間を表示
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
- 25分終了時の動画を選択／テスト再生

#### 25分終了時の動画について

次の順に探して再生します。

1. メニューの「終了時の動画を選択…」で選んだファイル
2. `~/Desktop/todo-list-pic/F5539C43-8FFE-44E8-B5D6-204C93370445.MP4`
3. `~/Desktop/todo-list-pic` 内の最初の動画（.mp4 / .mov / .m4v）

初回はデスクトップフォルダへのアクセス許可を求められるので「許可」してください。

ウィジェットの何もない部分をドラッグすると移動、端をドラッグするとサイズ変更できます。

### 必要環境

- macOS 13 Ventura 以降（Swift Charts を使用）
- Xcode または Command Line Tools（`xcode-select --install`）

### ビルドとインストール

```bash
git clone https://github.com/kanaji2002/todo-graph-mac.git
cd todo-graph-mac
./build.sh install   # ビルドして /Applications にコピーし、起動
```

`./build.sh` だけなら `build/TodoGraph.app` を作成します。
開発中は `swift run` でも起動できます。

ログイン時に自動起動したい場合は、`/Applications` に入れたあとメニューバーの「ログイン時に起動」をオンにしてください。

### データ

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

### 構成

```
Package.swift
Resources/Info.plist          # LSUIElement=true（Dock 非表示）
Sources/TodoGraph/
  App.swift                   # 起動処理・デスクトップ常駐ウィンドウ・メニューバー
  ContentView.swift           # 画面（ヘッダー / リスト / 入力欄 / 7日間グラフ）
  TodoStore.swift             # データモデル・JSON 保存・日別集計
build.sh                      # .app バンドル作成
```
