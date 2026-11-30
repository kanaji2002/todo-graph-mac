import SwiftUI
import AppKit
import Charts

struct ContentView: View {
    @EnvironmentObject var store: TodoStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HeaderView()
            PomodoroView()
            Divider()
            TodoListView()
                .frame(maxHeight: .infinity, alignment: .top)
            AddTodoField()
            Divider()
            WeeklyChartView()
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // 何もない部分をドラッグするとウィンドウを移動できる
        .background(WindowDragArea())
    }
}

// MARK: - ヘッダー（残り件数・今日の消化数）

struct HeaderView: View {
    @EnvironmentObject var store: TodoStore

    var body: some View {
        let done = store.completedTodayCount
        let remaining = store.pending.count
        let total = done + remaining

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(remaining)")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                    Text("Todo")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.blue)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 22))
                        Text("\(done)")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.green)
                    Text("今日の消化")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                Text(store.today, format: .dateTime.month().day().weekday(.abbreviated))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ProgressView(value: Double(done), total: Double(max(total, 1)))
                    .progressViewStyle(.linear)
                    .tint(.green)
                Text("\(done)/\(total)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: done)
    }
}

// MARK: - Todo リスト

struct TodoListView: View {
    @EnvironmentObject var store: TodoStore

    var body: some View {
        ScrollView {
            // 完了状態が変わった行を確実に再描画するため、内容（id: \.self）で識別する
            VStack(alignment: .leading, spacing: 2) {
                if store.pending.isEmpty {
                    Text(store.completedTodayCount > 0 ? "すべて完了！お疲れさまでした 🎉" : "Todo はありません")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 8)
                }
                ForEach(store.pending, id: \.self) { item in
                    TodoRow(item: item)
                }

                let completed = store.completedToday
                if !completed.isEmpty {
                    Text("今日完了")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 10)
                        .padding(.horizontal, 8)
                    ForEach(completed, id: \.self) { item in
                        TodoRow(item: item)
                    }
                }
            }
        }
        .scrollIndicators(.automatic)
    }
}

struct TodoRow: View {
    @EnvironmentObject var store: TodoStore
    let item: TodoItem

    @State private var hovering = false
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    private var done: Bool { item.completedAt != nil }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { store.toggle(item.id) }
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(done ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .help(done ? "未完了に戻す" : "完了にする")

            if editing {
                TextField("", text: $draft)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onSubmit { commitEdit() }
                    .onExitCommand { editing = false }
                    .onChange(of: focused) { isFocused in
                        if !isFocused && editing { commitEdit() }
                    }
            } else {
                Text(item.title)
                    .strikethrough(done)
                    .foregroundStyle(done ? .secondary : .primary)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { startEdit() }
            }

            if hovering && !editing {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { store.delete(item.id) }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(done ? "リストから外す（消化数の記録は残ります）" : "削除")
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(hovering ? Color.primary.opacity(0.07) : Color.clear)
        )
        .onHover { hovering = $0 }
        .contextMenu {
            Button(done ? "未完了に戻す" : "完了にする") { store.toggle(item.id) }
            Button("編集") { startEdit() }
            Divider()
            Button("削除", role: .destructive) { store.delete(item.id) }
        }
    }

    private func startEdit() {
        draft = item.title
        editing = true
        DispatchQueue.main.async { focused = true }
    }

    private func commitEdit() {
        store.rename(item.id, to: draft)
        editing = false
    }
}

// MARK: - 追加フィールド

struct AddTodoField: View {
    @EnvironmentObject var store: TodoStore
    @State private var title = ""

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 18))
                .foregroundStyle(.blue)
            TextField("新しい Todo を追加（Enter）", text: $title)
                .textFieldStyle(.plain)
                .onSubmit {
                    store.add(title)
                    title = ""
                }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.07))
        )
    }
}

// MARK: - 過去7日間のグラフ

struct WeeklyChartView: View {
    @EnvironmentObject var store: TodoStore

    var body: some View {
        let stats = store.stats(days: 7)
        let total = stats.reduce(0) { $0 + $1.count }
        let maxCount = stats.map(\.count).max() ?? 0
        let byKey = Dictionary(uniqueKeysWithValues: stats.map { (key(for: $0.date), $0) })

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("過去7日間の消化数")
                    .font(.headline)
                Spacer()
                Text("合計 \(total) 件・平均 \(String(format: "%.1f", Double(total) / 7.0)) 件/日")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Chart(stats) { stat in
                BarMark(
                    x: .value("日付", key(for: stat.date)),
                    y: .value("消化数", stat.count),
                    width: .ratio(0.6)
                )
                .foregroundStyle(stat.isToday ? Color.green : Color.blue.opacity(0.75))
                .cornerRadius(4)
                .annotation(position: .top, spacing: 2) {
                    if stat.count > 0 {
                        Text("\(stat.count)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .chartYScale(domain: 0...max(maxCount + 1, 4))
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel(centered: true) {
                        axisLabel(value.as(String.self), byKey: byKey)
                    }
                }
            }
            .frame(height: 150)
        }
    }

    @ViewBuilder
    private func axisLabel(_ k: String?, byKey: [String: DayStat]) -> some View {
        if let k, let stat = byKey[k] {
            VStack(spacing: 0) {
                Text(stat.date, format: .dateTime.weekday(.abbreviated))
                    .fontWeight(stat.isToday ? .bold : .regular)
                Text(k)
                    .font(.system(size: 9))
            }
            .foregroundStyle(stat.isToday ? Color.green : Color.secondary)
        }
    }

    private func key(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: date)
        return "\(c.month ?? 0)/\(c.day ?? 0)"
    }
}

// MARK: - ウィンドウ移動用

struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}
