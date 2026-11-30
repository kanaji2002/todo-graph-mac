import Foundation
import Combine

/// 1件のTodo
struct TodoItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var createdAt: Date = Date()
    /// 完了日時（未完了なら nil）
    var completedAt: Date? = nil
    /// 完了済みのTodoをリストから消したとき true。統計（消化数）には残す。
    var archived: Bool = false
}

/// 1日分の消化数
struct DayStat: Identifiable {
    let date: Date
    let count: Int
    let isToday: Bool
    var id: Date { date }
}

/// Todo の保存・読み込み（JSON）と集計を担当
@MainActor
final class TodoStore: ObservableObject {
    @Published private(set) var items: [TodoItem] = []
    /// 「今日」の0時。日付が変わったら更新され、画面も更新される。
    @Published private(set) var today: Date = Calendar.current.startOfDay(for: Date())

    let fileURL: URL
    private var timer: Timer?
    private var dayObserver: NSObjectProtocol?

    static func defaultURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("TodoGraph", isDirectory: true)
            .appendingPathComponent("todos.json")
    }

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? TodoStore.defaultURL()
        load()

        // 日付の変わり目を検知して表示を更新
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshDay() }
        }
        dayObserver = NotificationCenter.default.addObserver(
            forName: .NSCalendarDayChanged, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshDay() }
        }
    }

    // MARK: - 表示用

    /// 未完了のTodo（作成順）
    var pending: [TodoItem] {
        items.filter { $0.completedAt == nil && !$0.archived }
    }

    /// 今日完了したTodo（リストに表示するもの）
    var completedToday: [TodoItem] {
        items
            .filter { !$0.archived && isToday($0.completedAt) }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    /// 今日の消化数（リストから消したものも含む）
    var completedTodayCount: Int {
        items.filter { isToday($0.completedAt) }.count
    }

    /// 過去 days 日分（今日を含む、古い順）の消化数
    func stats(days: Int = 7) -> [DayStat] {
        let cal = Calendar.current
        var counts: [Date: Int] = [:]
        for item in items {
            if let done = item.completedAt {
                counts[cal.startOfDay(for: done), default: 0] += 1
            }
        }
        return (0..<days).reversed().compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let key = cal.startOfDay(for: day)
            return DayStat(date: key, count: counts[key] ?? 0, isToday: offset == 0)
        }
    }

    // MARK: - 操作

    func add(_ title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        items.append(TodoItem(title: trimmed))
        save()
    }

    func toggle(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].completedAt = items[i].completedAt == nil ? Date() : nil
        save()
    }

    func rename(_ id: UUID, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].title = trimmed
        save()
    }

    /// 未完了のTodoは削除。完了済みはリストから隠すだけ（消化数の記録は残す）。
    func delete(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        if items[i].completedAt == nil {
            items.remove(at: i)
        } else {
            items[i].archived = true
        }
        save()
    }

    func refreshDay() {
        let start = Calendar.current.startOfDay(for: Date())
        if start != today { today = start }
    }

    // MARK: - 永続化（JSON）

    private func isToday(_ date: Date?) -> Bool {
        guard let date else { return false }
        return Calendar.current.isDate(date, inSameDayAs: today)
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            items = try decoder.decode([TodoItem].self, from: data)
        } catch {
            // 壊れたファイルは退避して空で始める
            let backup = fileURL.deletingPathExtension().appendingPathExtension("broken-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            NSLog("TodoGraph: failed to decode todos.json (\(error)); moved to \(backup.path)")
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(items).write(to: fileURL, options: .atomic)
        } catch {
            NSLog("TodoGraph: failed to save todos.json: \(error)")
        }
    }
}
