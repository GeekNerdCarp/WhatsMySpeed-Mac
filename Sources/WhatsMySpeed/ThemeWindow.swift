import AppKit
import Combine
import WebKit
import WhatsMySpeedCore

/// The app's window drawn by one of the pages in Resources/Themes. The page draws the whole window, corners and
/// close button included. See Themes/README.md for the messages that pass between the page and the app.
@MainActor
final class ThemeWindow: NSWindow, WKScriptMessageHandler, WKNavigationDelegate {
    let design: WindowDesign
    private let model: AppModel
    private let open: (Tab) -> Void
    private let panels: ThemePanels
    private var web: WKWebView!
    private var changes: AnyCancellable?

    init(design: WindowDesign, model: AppModel, open: @escaping (Tab) -> Void) {
        self.design = design
        self.model = model
        self.open = open
        panels = ThemePanels(model: model)
        super.init(contentRect: NSRect(x: 0, y: 0, width: 720, height: 640),
                   styleMask: [.borderless, .closable, .miniaturizable], backing: .buffered, defer: false)
        title = "WhatsMySpeed"
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(WeakHandler(self), name: "wms")
        // As in any Mac window, the close and minimize buttons can't be reached with Tab, so Return never presses them.
        configuration.userContentController.addUserScript(WKUserScript(source: """
            document.querySelectorAll('button').forEach(b => {
                if (/^(close|minimi[sz]e)/i.test(b.getAttribute('aria-label') || b.title)) b.tabIndex = -1
            })
            """, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = self
        web.setValue(false, forKey: "drawsBackground")
        contentView = web
        // Otherwise AppKit tabs into the page when the window opens, which focuses its first button, often Close.
        makeFirstResponder(web)
        if let folder = Bundle.main.resourceURL?.appendingPathComponent("Themes") {
            web.loadFileURL(folder.appendingPathComponent("\(design.rawValue).html"), allowingReadAccessTo: folder)
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    // The page's drag message arrives after the click, when it is no longer the current event.
    private var mouseDown: NSEvent?
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { mouseDown = event }
        super.sendEvent(event)
    }
    // A borderless window has no buttons, so the standard versions of these only beep.
    override func performClose(_ sender: Any?) { close() }
    override func performMiniaturize(_ sender: Any?) { miniaturize(sender) }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        switch action {
        case "ready":
            guard let width = body["width"] as? Double, let height = body["height"] as? Double else { return }
            let old = frame
            setFrame(NSRect(x: old.midX - width / 2, y: old.midY - height / 2, width: width, height: height),
                     display: true)
            // objectWillChange fires before the change, so read the model on the next turn.
            changes = model.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in
                self?.push()
                self?.pushPanels()
            }
            push()
            // Wait for the page to switch screens, so the window never opens on the wrong one.
            pushPanels { [weak self] in
                self?.makeKeyAndOrderFront(nil)
                self?.invalidateShadow()
            }
        case "run": model.startTest()
        case "cancel": model.cancelTest()
        case "test": open(.test)
        case "history": open(.history)
        case "settings": open(.settings)
        case "about": open(.about)
        case "set":
            guard let key = body["key"] as? String, let value = body["value"] else { return }
            panels.set(key, to: value)
            pushPanels()
        case "clearHistory": panels.confirmClearHistory()
        case "openProject": NSWorkspace.shared.open(URL(string: "https://github.com/theshubh77/WhatsMySpeed")!)
        case "close": close()
        case "minimize": miniaturize(nil)
        case "drag": if let mouseDown, NSEvent.pressedMouseButtons & 1 == 1 { performDrag(with: mouseDown) }
        default: break
        }
    }

    private var lastState = ""

    private func push() {
        let progress = model.progress
        let phase: String
        switch progress?.phase {
        case nil: phase = "ready"
        case .ping: phase = "latency"
        case .download: phase = "download"
        case .upload: phase = "upload"
        case .done: phase = "done"
        }
        func json(_ value: Any?) -> Any { value ?? NSNull() }
        let state: [String: Any] = [
            "phase": phase, "fraction": progress?.fraction ?? 0, "server": progress?.server ?? "Cloudflare",
            "ping": json(progress?.pingMs), "jitter": json(progress?.jitterMs),
            "download": json(progress?.downloadMbps), "upload": json(progress?.uploadMbps),
            "error": json(model.testError),
            "note": model.config.testService.note(model.testLength),
            "phaseSeconds": progress?.phaseSeconds ?? model.config.testService.phaseSeconds(model.testLength),
            "downloadTrace": model.downloadTrace, "uploadTrace": model.uploadTrace,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: state, options: .sortedKeys) else { return }
        let text = String(decoding: data, as: UTF8.self)
        guard text != lastState else { return }
        lastState = text
        web.evaluateJavaScript("wms.update(\(text))")
    }

    private var lastPanels = ""
    private var shownTab: Tab?

    private func pushPanels(then done: @escaping () -> Void = {}) {
        let state = panels.state(entering: shownTab != model.tab)
        shownTab = model.tab
        guard let data = try? JSONSerialization.data(withJSONObject: state, options: .sortedKeys) else { return done() }
        let text = String(decoding: data, as: UTF8.self)
        guard text != lastPanels else { return done() }
        lastPanels = text
        web.evaluateJavaScript("wmsPanels.update(\(text))") { _, _ in done() }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        action.request.url?.isFileURL == true ? .allow : .cancel
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        lastState = ""
        lastPanels = ""
        shownTab = nil
        webView.reload()
    }
}

/// WKUserContentController keeps its handler alive, which would leak the window.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: ThemeWindow?
    init(_ target: ThemeWindow) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
