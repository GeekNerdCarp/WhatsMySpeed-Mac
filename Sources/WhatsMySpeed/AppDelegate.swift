import AppKit
import SwiftUI
import WhatsMySpeedCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = AppModel()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let speedLine = NSMenuItem()
    private let todayLine = NSMenuItem()
    private var window: NSWindow?
    private var themeWindow: ThemeWindow?
    private var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Without this, App Nap slows the timer and the meter falls behind.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                         reason: "Live network speed")
        NSApp.mainMenu = makeMainMenu()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        model.onChange = { [weak self] in self?.refresh() }
        // Picking a theme in Settings changes the open window. Wait until the control that did it has finished.
        model.onDesignChange = { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.window?.isVisible == true || self.themeWindow?.isVisible == true else { return }
                self.show(self.model.tab)
            }
        }
        model.start()
        _ = UpdateService.shared // starts scheduled update checks
        if model.isFirstLaunch { show(.test) }
    }

    /// Opening the app again shows its window, as there is no Dock icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        show(model.tab)
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { model.flush() }

    // MARK: Menu bar

    private func refresh() {
        let down = model.format(model.speed.downloadBps), up = model.format(model.speed.uploadBps)
        let image = (model.config.meterStyle == .plain ? meterImage(config: model.config, download: down, upload: up)
                                                       : styledMeterImage(config: model.config, speed: model.speed, recent: model.recent))
            ?? NSImage(systemSymbolName: "arrow.up.arrow.down", accessibilityDescription: nil)
        let summary = "Download \(down.text), upload \(up.text)"
        statusItem.button?.image = image
        statusItem.button?.setAccessibilityLabel(summary)
        statusItem.button?.toolTip = "\(summary)\n\(connectionName)"
        let today = model.history.today()
        speedLine.title = "↓ \(down.text)   ↑ \(up.text)"
        todayLine.title = "Today: ↓ \(formatBytes(today.downloadBytes).text)   ↑ \(formatBytes(today.uploadBytes).text)"
        window?.appearance = model.config.theme.appearance
    }

    private var connectionName: String {
        model.config.networkAdapter.isEmpty ? "All connections" : model.config.networkAdapterName
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        model.refreshLoginStatus()
        let config = model.config
        speedLine.isEnabled = false
        todayLine.isEnabled = false
        todayLine.isHidden = !config.historyEnabled
        menu.addItem(speedLine)
        menu.addItem(todayLine)
        menu.addItem(.separator())
        menu.addItem(ActionItem("Speed Test…") { [weak self] in self?.show(.test) })
        menu.addItem(ActionItem("Usage History…") { [weak self] in self?.show(.history) })
        menu.addItem(.separator())
        addChoices("Show", \.displayMode, to: menu)
        addChoices("Menu Bar Style", \.meterStyle, to: menu)
        addChoices("Layout", \.layout, to: menu)
        addChoices("Labels", \.labelStyle, to: menu)
        addChoices("Unit", \.speedUnit, to: menu)
        addSubmenu("Refresh", to: menu, items: Config.sampleRates.map { rate in
            ActionItem(rateTitle(rate), checked: rate == config.sampleRateSec) { [model] in
                model.config.sampleRateSec = rate
            }
        })
        addSubmenu("Connection", to: menu, items: connectionItems())
        addChoices("Speed Test Service", \.testService, to: menu)
        addChoices("Speed Test Server", \.testServer, to: menu)
        addChoices("Speed Test Length", \.testLength, to: menu)
        addSubmenu("Theme", to: menu, items: WindowDesign.allCases.map { design in
            ActionItem(design.title, checked: design == config.windowDesign) { [weak self] in
                self?.model.config.windowDesign = design
                self?.show(.test)
            }
        })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Open at Login", checked: model.opensAtLogin) { [weak self] in
            guard let self else { return }
            model.setOpensAtLogin(!model.opensAtLogin)
            if model.loginError != nil { show(.settings) }
        })
        menu.addItem(ActionItem("Settings…", key: ",") { [weak self] in self?.show(.settings) })
        menu.addItem(ActionItem("Check for Updates…") { UpdateService.shared.checkForUpdates() })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Quit WhatsMySpeed", key: "q") { NSApp.terminate(nil) })
    }

    private func connectionItems() -> [NSMenuItem] {
        let selected = model.config.networkAdapter
        return connectionChoices(selected: selected, savedName: model.config.networkAdapterName).map { id, name in
            ActionItem(name, checked: id == selected) { [model] in model.selectAdapter(id, name: name) }
        }
    }

    private func addChoices<T: Named>(_ title: String, _ path: WritableKeyPath<Config, T>, to menu: NSMenu) {
        addSubmenu(title, to: menu, items: T.allCases.map { choice in
            ActionItem(choice.title, checked: model.config[keyPath: path] == choice) { [model] in
                model.config[keyPath: path] = choice
            }
        })
    }

    private func addSubmenu(_ title: String, to menu: NSMenu, items: [NSMenuItem]) {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.submenu = NSMenu()
        items.forEach { parent.submenu!.addItem($0) }
        menu.addItem(parent)
    }

    // MARK: Window

    /// One window shows at a time: the theme's, or the standard one when no theme is chosen.
    private func show(_ tab: Tab) {
        model.tab = tab
        if model.config.windowDesign != .standard {
            showTheme()
            return
        }
        let previous = themeWindow?.isVisible == true ? themeWindow : nil
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: MainView(model: model, open: { [weak self] in self?.show($0) })))
            window.title = "WhatsMySpeed"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.appearance = model.config.theme.appearance
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        if let previous, let window { Self.center(window, on: previous) }
        window?.makeKeyAndOrderFront(nil)
        previous?.close()
    }

    private func showTheme() {
        NSApp.activate(ignoringOtherApps: true)
        if let themeWindow, themeWindow.design == model.config.windowDesign {
            themeWindow.makeKeyAndOrderFront(nil)
            return
        }
        let previous = [themeWindow, window].compactMap { $0 }.first { $0.isVisible }
        let next = ThemeWindow(design: model.config.windowDesign, model: model) { [weak self] in self?.show($0) }
        if let previous { Self.center(next, on: previous) } else { next.center() }
        // The window appears once its page has loaded. Closing it frees the page's memory.
        NotificationCenter.default.addObserver(self, selector: #selector(themeWindowClosed),
                                               name: NSWindow.willCloseNotification, object: next)
        let old = themeWindow
        themeWindow = next
        old?.close()
        window?.orderOut(nil)
    }

    @objc private func themeWindowClosed(_ notification: Notification) {
        if notification.object as? NSWindow === themeWindow { themeWindow = nil }
    }

    private static func center(_ window: NSWindow, on other: NSWindow) {
        window.setFrameOrigin(NSPoint(x: other.frame.midX - window.frame.width / 2,
                                      y: other.frame.midY - window.frame.height / 2))
    }

    /// Never shown for a menu bar app, but it provides the standard shortcuts.
    private func makeMainMenu() -> NSMenu {
        let items = NSMenu()
        items.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        items.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        items.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let main = NSMenu()
        let parent = NSMenuItem()
        parent.submenu = items
        main.addItem(parent)
        return main
    }
}

/// Connections to offer, keeping a saved one that is currently disconnected.
func connectionChoices(selected: String, savedName: String) -> [(id: String, name: String)] {
    var choices = [(id: "", name: "All Connections")]
    choices += listAdapters().map { ($0.id, "\($0.name) (\($0.id))") }
    if !choices.contains(where: { $0.id == selected }) { choices.append((selected, savedName)) }
    return choices
}

extension AppModel {
    func selectAdapter(_ id: String, name: String) {
        var updated = config
        updated.networkAdapter = id
        updated.networkAdapterName = id.isEmpty ? "" : name
        config = updated
    }
}

private final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, key: String = "", checked: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
        state = checked ? .on : .off
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    @objc private func run() { handler() }
}
