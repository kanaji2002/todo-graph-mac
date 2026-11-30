import AppKit
import SwiftUI
import Combine
import ServiceManagement

@main
struct TodoGraphMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        // Dock に出さず、メニューバーとデスクトップに常駐
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}

/// ボーダーレスでも文字入力できるウィンドウ
final class WidgetWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = TodoStore()
    private let pomodoro = PomodoroTimer()
    private let finishVideo = FinishVideoPlayer()
    private var window: WidgetWindow!
    private var statusItem: NSStatusItem!
    private var cancellables = Set<AnyCancellable>()

    private let frameName = "TodoGraphWidget"
    private let defaultSize = NSSize(width: 340, height: 700)

    private enum Keys {
        static let alwaysOnTop = "alwaysOnTop"
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        setupPomodoro()
        setupWindow()
        setupStatusItem()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWidget()
        return true
    }

    // MARK: - Window

    private func setupWindow() {
        let window = WidgetWindow(
            contentRect: NSRect(origin: .zero, size: defaultSize),
            styleMask: [.borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 320, height: 500)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        // 背景：すりガラス + 角丸
        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = Self.roundedMask(radius: 22)

        let hosting = NSHostingView(
            rootView: ContentView()
                .environmentObject(store)
                .environmentObject(pomodoro)
        )
        hosting.sizingOptions = []
        hosting.translatesAutoresizingMaskIntoConstraints = false
        effect.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: effect.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: effect.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: effect.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: effect.bottomAnchor),
        ])
        window.contentView = effect

        self.window = window
        applyLevel()

        if !window.setFrameUsingName(frameName) {
            placeAtDefaultPosition()
        }
        window.setFrameAutosaveName(frameName)
        window.orderFrontRegardless()
        window.invalidateShadow()
    }

    private func placeAtDefaultPosition() {
        guard let screen = NSScreen.main else { return }
        let vf = screen.visibleFrame
        let origin = NSPoint(x: vf.minX + 40, y: vf.maxY - 40 - defaultSize.height)
        window.setFrame(NSRect(origin: origin, size: defaultSize), display: true)
    }

    /// 通常はデスクトップ上（他のウィンドウの後ろ）。設定で常に最前面にもできる。
    private func applyLevel() {
        if UserDefaults.standard.bool(forKey: Keys.alwaysOnTop) {
            window.level = .floating
        } else {
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        }
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    private func showWidget() {
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKey()
    }

    // MARK: - Pomodoro

    private func setupPomodoro() {
        // 25分終了 → デスクトップ/todo-list-pic の動画を再生
        pomodoro.onFocusFinished = { [weak self] in
            self?.finishVideo.play()
        }
        // 5分終了 → 通知音だけ
        pomodoro.onRestFinished = {
            NSSound(named: "Glass")?.play()
        }
    }

    // MARK: - Menu bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "checklist", accessibilityDescription: "TodoGraph")
            button.imagePosition = .imageLeading
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        // メニューバーに今日の消化数を表示
        store.$items.combineLatest(store.$today)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateStatusTitle() }
            .store(in: &cancellables)
        // ポモドーロ実行中は残り時間も表示
        pomodoro.$remaining.combineLatest(pomodoro.$isRunning)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateStatusTitle() }
            .store(in: &cancellables)
    }

    private func updateStatusTitle() {
        var title = " \(store.completedTodayCount)"
        if pomodoro.isRunning {
            title += "  🍅 \(pomodoro.display)"
        }
        statusItem.button?.title = title
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let header = NSMenuItem(title: "今日の消化: \(store.completedTodayCount) 件 / 残り \(store.pending.count) 件", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        let visible = window.isVisible
        menu.addItem(item(visible ? "ウィジェットを隠す" : "ウィジェットを表示", #selector(toggleVisible)))

        let onTop = item("常に最前面に表示", #selector(toggleOnTop))
        onTop.state = UserDefaults.standard.bool(forKey: Keys.alwaysOnTop) ? .on : .off
        menu.addItem(onTop)

        menu.addItem(item("位置とサイズをリセット", #selector(resetPosition)))

        let login = item("ログイン時に起動", #selector(toggleLaunchAtLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(item("データ（JSON）をFinderで表示", #selector(revealData)))
        menu.addItem(.separator())

        let video = finishVideo.videoURL?.lastPathComponent ?? "見つかりません"
        let videoInfo = NSMenuItem(title: "25分終了時の動画: \(video)", action: nil, keyEquivalent: "")
        videoInfo.isEnabled = false
        menu.addItem(videoInfo)
        menu.addItem(item("終了時の動画を選択…", #selector(chooseVideo)))
        menu.addItem(item("終了時の動画をテスト再生", #selector(testVideo)))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "TodoGraph を終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        return i
    }

    @objc private func toggleVisible() {
        if window.isVisible { window.orderOut(nil) } else { showWidget() }
    }

    @objc private func toggleOnTop() {
        let d = UserDefaults.standard
        d.set(!d.bool(forKey: Keys.alwaysOnTop), forKey: Keys.alwaysOnTop)
        applyLevel()
    }

    @objc private func resetPosition() {
        placeAtDefaultPosition()
        showWidget()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert(error: error)
            alert.informativeText = "TodoGraph.app を /Applications に置いてから再度お試しください。\n\(error.localizedDescription)"
            alert.runModal()
        }
    }

    @objc private func chooseVideo() {
        finishVideo.chooseVideo()
    }

    @objc private func testVideo() {
        finishVideo.play()
    }

    @objc private func revealData() {
        let url = store.fileURL
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.open(url.deletingLastPathComponent())
        }
    }

    // MARK: - Main menu（コピー＆ペーストなどのショートカット用）

    private func setupMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: "TodoGraph を終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "編集")
        edit.addItem(NSMenuItem(title: "取り消す", action: Selector(("undo:")), keyEquivalent: "z"))
        edit.addItem(NSMenuItem(title: "やり直す", action: Selector(("redo:")), keyEquivalent: "Z"))
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: "カット", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: "コピー", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "ペースト", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: "すべてを選択", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        main.addItem(editItem)

        NSApp.mainMenu = main
    }
}
