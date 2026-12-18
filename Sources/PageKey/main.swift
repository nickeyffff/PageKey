// PageKey — 仅当指定 App 在前台时，把右侧修饰键临时改成翻页键
//
// 原理：不拦截按键事件，因此**不需要「辅助功能」授权**。
// 在目标 App 激活 / 失活时，用系统自带的 /usr/bin/hidutil 在 HID 层
// 应用或撤销键盘映射。切换瞬时生效，其他 App 里按键保持原样。
//
// 构建：make app

let PageKeyVersion = "1.2.0"

import SwiftUI

let MAP_OFF = "{\"UserKeyMapping\":[]}"

// ---------- 提示条（HUD） ----------
final class HUD: NSPanel {
    private let label = NSTextField(labelWithString: "")

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 380, height: 92),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isFloatingPanel = true
        level = .statusBar
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        alphaValue = 0

        let blur = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 380, height: 92))
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = 14
        blur.layer?.masksToBounds = true
        blur.autoresizingMask = [.width, .height]

        label.frame = NSRect(x: 18, y: 14, width: 344, height: 64)
        label.autoresizingMask = [.width, .height]
        label.alignment = .left
        label.maximumNumberOfLines = 4
        label.lineBreakMode = .byWordWrapping
        blur.addSubview(label)
        contentView = blur
    }

    func show(text: String) {
        label.attributedStringValue = HUD.render(text)
        guard let screen = NSScreen.main else { return }
        let f = screen.visibleFrame
        let size = frame.size
        setFrameOrigin(NSPoint(x: f.maxX - size.width - 24, y: f.maxY - size.height - 24))
        alphaValue = 0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            animator().alphaValue = 1
        }
    }

    func hide() {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.35
            animator().alphaValue = 0
        }, completionHandler: { self.orderOut(nil) })
    }

    static func render(_ text: String) -> NSAttributedString {
        let lines = text.components(separatedBy: "\n")
        let out = NSMutableAttributedString()
        for (i, line) in lines.enumerated() {
            let font: NSFont = i == 0
                ? .systemFont(ofSize: 14, weight: .semibold)
                : .systemFont(ofSize: 12, weight: .regular)
            let color: NSColor = i == 0 ? .labelColor : .secondaryLabelColor
            out.append(NSAttributedString(string: i == lines.count - 1 ? line : line + "\n",
                attributes: [.font: font, .foregroundColor: color]))
        }
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        out.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: out.length))
        return out
    }
}

// ---------- App ----------
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var settings = Settings.load()
    var settingsWindow: NSWindow?
    var statusItem: NSStatusItem?
    var hud = HUD()
    var hudFade: DispatchWorkItem?
    var targetFrontmost = false
    let queue = DispatchQueue(label: "pagekey.hidutil", qos: .userInitiated)

    // --- hidutil 应用/撤销 ---
    func apply(_ on: Bool) {
        let mapping = on ? settings.mapping : MAP_OFF
        queue.async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/hidutil")
            p.arguments = ["property", "--set", mapping]
            do { try p.run(); p.waitUntilExit() } catch {
                DispatchQueue.main.async {
                    self.showHUD("hidutil 调用失败：\(error.localizedDescription)")
                }
            }
        }
    }

    // --- 生命周期 ---
    func applicationDidFinishLaunching(_ n: Notification) {
        if cliArgs.contains("--dump-menu") {
            settings.showIcon = true
            refreshMenu()
            for item in statusItem?.menu?.items ?? [] {
                if item.isSeparatorItem { print("---"); continue }
                let mark = item.state == .on ? "[x]" : "[ ]"
                let key = item.keyEquivalent.isEmpty ? "" : "   ⌘\(item.keyEquivalent.uppercased())"
                print("\(mark) \(item.title)\(key)\(item.isEnabled ? "" : "   (置灰)")")
            }
            exit(0)
        }

        setupAppObserver()
        setupSignalHandlers()
        refreshMenu()
        apply(false)
        // 手动打开时始终显示设置，包括已经保存过配置的冷启动。
        let event = NSAppleEventManager.shared().currentAppleEvent
        let loginItem = event?.paramDescriptor(forKeyword: keyAEPropData)?.typeCodeValue == keyAELaunchedAsLogInItem
            || event?.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem) != nil
        if !loginItem && !cliArgs.contains("--quiet") && ids.isEmpty {
            DispatchQueue.main.async { self.showSettings() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.syncWithFrontmost() }
    }

    func syncWithFrontmost(force: Bool = false) {
        let app = NSWorkspace.shared.frontmostApplication
        let id = app?.bundleIdentifier ?? ""
        let hit = settings.targets.contains(id) && !settings.bindings.isEmpty
        guard force || hit != targetFrontmost else { return }
        let changed = hit != targetFrontmost
        targetFrontmost = hit
        apply(hit)
        refreshMenu()
        guard changed else { return }
        if hit {
            showHUD("PageKey 已启用 · \(app?.localizedName ?? id)\n\(settings.summary)")
        } else if settings.notifyOnLeave {
            showHUD("PageKey 已挂起 · 按键已恢复原功能\n切回目标 App 即自动启用")
        }
    }

    var signalSources: [DispatchSourceSignal] = []

    @objc func setupSignalHandlers() {
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            src.setEventHandler { self.hardExit() }
            src.resume()
            signalSources.append(src)
        }
    }

    func hardExit() {
        clearMapping()
        exit(0)
    }

    func applicationWillTerminate(_ n: Notification) { clearMapping() }

    func clearMapping() {
        queue.sync {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/hidutil")
            p.arguments = ["property", "--set", MAP_OFF]
            do { try p.run(); p.waitUntilExit() } catch { NSLog("hidutil: %@", error.localizedDescription) }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @objc func showSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = settingsWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let view = SettingsView(draft: settings, preview: { self.preview($0) }, save: { value in
            self.settings = value
            value.save()
            self.hud.hide()
            self.settingsWindow?.close()
            self.syncWithFrontmost(force: true)
        }, cancel: { self.settingsWindow?.close() })
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable]
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.title = "PageKey 设置"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.collectionBehavior = .moveToActiveSpace
        window.center()
        settingsWindow = window
        refreshMenu()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        settingsWindow = nil
        refreshMenu()
    }

    func setupAppObserver() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { _ in self.syncWithFrontmost() }
    }

    func refreshMenu() {
        guard settings.showIcon else {
            if let item = statusItem { NSStatusBar.system.removeStatusItem(item) }
            statusItem = nil
            return
        }
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            statusItem?.menu = NSMenu()
            statusItem?.menu?.autoenablesItems = false
        }
        guard let statusItem = statusItem else { return }
        if let btn = statusItem.button {
            let name = targetFrontmost ? "keyboard.fill" : "keyboard"
            let img = NSImage(systemSymbolName: name, accessibilityDescription: "PageKey")
            img?.isTemplate = true
            btn.image = img
            btn.toolTip = targetFrontmost ? "PageKey：已启用" : "PageKey：待命"
        }
        statusItem.menu?.removeAllItems()
        let state = NSMenuItem(title: targetFrontmost ? "状态：已启用" : "状态：待命",
                               action: nil, keyEquivalent: "")
        state.isEnabled = false
        statusItem.menu?.addItem(state)
        let scopeLabel = settings.targets.count == 1 ? settings.targets[0] : "\(settings.targets.count) 个程序"
        let scope = NSMenuItem(title: "生效范围：\(scopeLabel)",
                               action: nil, keyEquivalent: "")
        scope.isEnabled = false
        statusItem.menu?.addItem(scope)
        statusItem.menu?.addItem(.separator())
        let hudToggle = NSMenuItem(title: "显示切换提示条",
                                   action: #selector(toggleHUD), keyEquivalent: "")
        hudToggle.isEnabled = settingsWindow == nil
        hudToggle.state = settings.hudEnabled ? .on : .off
        statusItem.menu?.addItem(hudToggle)

        let toggle = NSMenuItem(title: "切走时也提示",
                                action: #selector(toggleLeaveNotice), keyEquivalent: "")
        toggle.state = (settings.hudEnabled && settings.notifyOnLeave) ? .on : .off
        toggle.isEnabled = settingsWindow == nil && settings.hudEnabled          // 总开关关掉时，子选项置灰
        statusItem.menu?.addItem(toggle)

        statusItem.menu?.addItem(NSMenuItem(title: "预览提示条", action: #selector(testHUD), keyEquivalent: ""))
        statusItem.menu?.addItem(NSMenuItem(title: "设置…", action: #selector(showSettings), keyEquivalent: ","))
        statusItem.menu?.addItem(.separator())
        statusItem.menu?.addItem(NSMenuItem(title: "退出 PageKey", action: #selector(quit), keyEquivalent: ""))
        for item in statusItem.menu?.items ?? [] { item.target = self }
    }

    @objc func toggleHUD() {
        settings.hudEnabled.toggle()
        UserDefaults.standard.set(settings.hudEnabled, forKey: "hudEnabled")
        if !settings.hudEnabled { hud.hide() }
        refreshMenu()
    }

    @objc func toggleLeaveNotice() {
        settings.notifyOnLeave.toggle()
        UserDefaults.standard.set(settings.notifyOnLeave, forKey: "notifyOnLeave")
        refreshMenu()
    }

    @objc func testHUD() { preview(settings) }

    func preview(_ value: Settings) {
        showHUD("PageKey 提示条预览\n" + value.summary, force: true)
    }
    @objc func quit() { NSApp.terminate(nil) }

    func showHUD(_ text: String, force: Bool = false) {
        guard settings.hudEnabled || force else { return }
        hudFade?.cancel()
        hud.show(text: text)
        let work = DispatchWorkItem { self.hud.hide() }
        hudFade = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6, execute: work)
    }
}

// ---------- 入口 ----------
let cliArgs = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-psn_") }

let usage = """
PageKey \(PageKeyVersion) — 只在指定 App 前台时启用按键绑定

用法:
  PageKey [bundle-id ...] [选项]

选项:
  --quiet     启动时不显示设置窗口
  --no-hud    不显示切换提示条（等价于菜单里关掉「显示切换提示条」）
  --reset     清除全局键位映射，恢复正常
  --list      打印当前前台 App 的 bundle id（用来查目标 id）
  --version   版本号
  -h, --help  本帮助

示例:
  PageKey com.microsoft.rdc.macos
  PageKey com.apple.Terminal com.microsoft.rdc.macos --quiet
"""

if cliArgs.contains("--version") { print("PageKey \(PageKeyVersion)"); exit(0) }
if cliArgs.contains("-h") || cliArgs.contains("--help") { print(usage); exit(0) }

if cliArgs.contains("--list") {
    if let app = NSWorkspace.shared.frontmostApplication {
        print("前台 App: \(app.localizedName ?? "?")  bundle id: \(app.bundleIdentifier ?? "?")")
    }
    exit(0)
}

let ids = cliArgs.filter { !$0.hasPrefix("-") }
let app = NSApplication.shared

// 单实例保护
if let bid = Bundle.main.bundleIdentifier {
    let others = NSRunningApplication.runningApplications(withBundleIdentifier: bid)
        .filter { $0.processIdentifier != getpid() }
    if !others.isEmpty {
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: .init())
        exit(0)
    }
}

if cliArgs.contains("--reset") {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/hidutil")
    p.arguments = ["property", "--set", MAP_OFF]
    try? p.run(); p.waitUntilExit()
    print("已清除全局键位映射（恢复正常）")
    exit(0)
}

let delegate = AppDelegate()
if !ids.isEmpty { delegate.settings.targets = Set(ids).sorted() }
if cliArgs.contains("--no-hud") { delegate.settings.hudEnabled = false }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
