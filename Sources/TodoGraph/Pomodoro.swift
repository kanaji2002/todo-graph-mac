import AppKit
import AVKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Timer model

/// 25分（集中）/ 5分（休憩）の2種類だけを選べるポモドーロタイマー
@MainActor
final class PomodoroTimer: ObservableObject {
    enum Mode: Int, CaseIterable, Identifiable {
        case focus = 25
        case rest = 5

        var id: Int { rawValue }
        var duration: TimeInterval { TimeInterval(rawValue * 60) }
        var label: String { "\(rawValue)分" }
    }

    @Published private(set) var mode: Mode = .focus
    @Published private(set) var remaining: TimeInterval = Mode.focus.duration
    @Published private(set) var isRunning = false

    /// 25分が終わったときに呼ばれる
    var onFocusFinished: (() -> Void)?
    /// 5分が終わったときに呼ばれる
    var onRestFinished: (() -> Void)?

    private var endDate: Date?
    private var ticker: Timer?

    var progress: Double { 1 - remaining / mode.duration }
    var isPristine: Bool { !isRunning && remaining == mode.duration }

    var display: String {
        let secs = Int(remaining.rounded(.up))
        return String(format: "%02d:%02d", secs / 60, secs % 60)
    }

    /// 25分 / 5分 を選ぶ（実行中は止めて、選んだ時間にリセット）
    func select(_ newMode: Mode) {
        stopTicker()
        isRunning = false
        endDate = nil
        mode = newMode
        remaining = newMode.duration
    }

    func start() {
        guard !isRunning else { return }
        if remaining <= 0 { remaining = mode.duration }
        endDate = Date().addingTimeInterval(remaining)
        isRunning = true
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(ticker!, forMode: .common)
    }

    func pause() {
        guard isRunning else { return }
        tick()
        stopTicker()
        isRunning = false
        endDate = nil
    }

    func toggle() { isRunning ? pause() : start() }

    func reset() { select(mode) }

    private func tick() {
        guard let endDate else { return }
        remaining = max(0, endDate.timeIntervalSinceNow)
        if remaining <= 0 { finish() }
    }

    private func finish() {
        let finished = mode
        stopTicker()
        isRunning = false
        endDate = nil
        // 集中のあとは休憩、休憩のあとは集中を「選択」しておく（自動では開始しない）
        select(finished == .focus ? .rest : .focus)
        switch finished {
        case .focus: onFocusFinished?()
        case .rest: onRestFinished?()
        }
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }
}

// MARK: - Video on finish

/// 25分終了時に再生する動画の場所と再生ウィンドウ
@MainActor
final class FinishVideoPlayer: NSObject, NSWindowDelegate {
    static let defaultsKey = "pomodoroVideoPath"
    /// 既定：デスクトップ/todo-list-pic の動画
    static let defaultFolder = URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent("Desktop/todo-list-pic", isDirectory: true)
    static let defaultFileName = "F5539C43-8FFE-44E8-B5D6-204C93370445.MP4"

    private var window: NSWindow?
    private var player: AVPlayer?
    private var endObserver: NSObjectProtocol?

    /// 再生する動画。設定 → 既定ファイル → フォルダ内の最初の動画、の順に探す
    var videoURL: URL? {
        let fm = FileManager.default
        if let saved = UserDefaults.standard.string(forKey: Self.defaultsKey), fm.fileExists(atPath: saved) {
            return URL(fileURLWithPath: saved)
        }
        let preferred = Self.defaultFolder.appendingPathComponent(Self.defaultFileName)
        if fm.fileExists(atPath: preferred.path) { return preferred }
        let videoExts: Set<String> = ["mp4", "mov", "m4v"]
        let files = (try? fm.contentsOfDirectory(at: Self.defaultFolder, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { videoExts.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .first
    }

    func chooseVideo() {
        let panel = NSOpenPanel()
        panel.title = "25分終了時に再生する動画を選択"
        panel.allowedContentTypes = [.movie]
        panel.allowsMultipleSelection = false
        panel.directoryURL = Self.defaultFolder
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            UserDefaults.standard.set(url.path, forKey: Self.defaultsKey)
        }
    }

    func play() {
        guard let url = videoURL else {
            NSSound(named: "Glass")?.play()
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "25分経過しました"
            alert.informativeText = "動画が見つかりませんでした。\n\(Self.defaultFolder.path) に動画を置くか、メニューバーの「終了時の動画を選択…」で指定してください。"
            alert.runModal()
            return
        }
        close()

        let player = AVPlayer(url: url)
        self.player = player

        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .floating
        view.videoGravity = .resizeAspect

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 640),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "🍅 25分お疲れさまでした"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.backgroundColor = .black
        window.contentView = view
        window.delegate = self
        window.center()
        self.window = window

        // 動画の縦横比に合わせてウィンドウの大きさを調整
        Task { [weak self] in
            await self?.fitWindow(to: AVURLAsset(url: url))
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: player.currentItem, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                self?.close()
            }
        }

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        player.play()
    }

    func close() {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        player?.pause()
        player = nil
        if let window {
            window.delegate = nil
            window.orderOut(nil)
        }
        window = nil
    }

    func windowWillClose(_ notification: Notification) {
        player?.pause()
        player = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        window = nil
    }

    private func fitWindow(to asset: AVURLAsset) async {
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let loaded = try? await track.load(.naturalSize, .preferredTransform)
        else { return }
        let rect = CGRect(origin: .zero, size: loaded.0).applying(loaded.1)
        let videoSize = CGSize(width: abs(rect.width), height: abs(rect.height))
        guard videoSize.width > 0, videoSize.height > 0,
              let window, let screen = window.screen ?? NSScreen.main else { return }

        let maxW = screen.visibleFrame.width * 0.6
        let maxH = screen.visibleFrame.height * 0.8
        let scale = min(maxW / videoSize.width, maxH / videoSize.height, 1)
        let content = NSSize(width: videoSize.width * scale, height: videoSize.height * scale)
        window.contentAspectRatio = videoSize
        window.setContentSize(content)
        window.center()
    }
}

// MARK: - View

struct PomodoroView: View {
    @EnvironmentObject var timer: PomodoroTimer

    var body: some View {
        let tint: Color = timer.mode == .focus ? .red : .green

        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Text("🍅")
                    .font(.system(size: 20))
                Text(timer.display)
                    .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(timer.isRunning ? tint : .primary)

                Spacer(minLength: 4)

                Picker("", selection: Binding(
                    get: { timer.mode },
                    set: { timer.select($0) }
                )) {
                    ForEach(PomodoroTimer.Mode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("25分（集中）か5分（休憩）を選択")

                Button {
                    timer.toggle()
                } label: {
                    Image(systemName: timer.isRunning ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(tint)
                }
                .buttonStyle(.plain)
                .help(timer.isRunning ? "一時停止" : "開始")

                Button {
                    timer.reset()
                } label: {
                    Image(systemName: "arrow.counterclockwise.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .disabled(timer.isPristine)
                .help("リセット")
            }

            ProgressView(value: timer.progress)
                .progressViewStyle(.linear)
                .tint(tint)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.primary.opacity(0.07))
        )
    }
}
