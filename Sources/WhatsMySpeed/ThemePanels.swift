import AppKit
import WhatsMySpeedCore

/// A setting as a theme shows it: a name, the choices with their titles, and how to save a new value.
@MainActor
private struct Row {
    let key: String
    let label: String
    let value: Any
    var options: [(value: Any, title: String)] = []
    var disabled = false
    var error: String?
    var button: String?
    let set: (Any) -> Void

    var json: [String: Any] {
        var row: [String: Any] = ["key": key, "label": label, "value": value, "disabled": disabled,
                                  "kind": button != nil ? "button" : options.isEmpty ? "toggle" : "choice",
                                  "options": options.map { ["value": $0.value, "title": $0.title] }]
        if let error { row["error"] = error }
        if let button { row["button"] = button }
        return row
    }
}

/// History, Settings and About for the themes, worded and formatted here. Themes/panels.js draws them.
@MainActor
final class ThemePanels {
    private let model: AppModel
    private var connections: [(id: String, name: String)] = []
    private var lastHistory: (HistoryData, Config)?

    init(model: AppModel) { self.model = model }

    /// What changed for the screen that shows. The page keeps the rest from before.
    func state(entering: Bool) -> [String: Any] {
        switch model.tab {
        case .test:
            return ["screen": "test"]
        case .history:
            var state: [String: Any] = ["screen": "history"]
            // The model changes many times a second during a test. Only format the history when it did.
            if entering || lastHistory?.0 != model.history || lastHistory?.1 != model.config { state["history"] = history }
            lastHistory = (model.history, model.config)
            return state
        case .settings:
            if entering {
                model.refreshLoginStatus()
                connections = connectionChoices(selected: model.config.networkAdapter,
                                                savedName: model.config.networkAdapterName)
            }
            return ["screen": "settings", "settings": groups.map { ["title": $0.title, "rows": $0.rows.map(\.json)] }]
        case .about:
            return entering ? ["screen": "about", "about": about] : ["screen": "about"]
        }
    }

    func set(_ key: String, to value: Any) {
        if key == "history_enabled" {
            if let value = value as? Bool { model.config.historyEnabled = value }
            return
        }
        groups.flatMap(\.rows).first { $0.key == key && !$0.disabled }?.set(value)
    }

    func confirmClearHistory() {
        let alert = NSAlert()
        alert.messageText = "Clear all usage and speed test history?"
        alert.informativeText = "This can't be undone."
        alert.addButton(withTitle: "Clear History").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { model.clearHistory() }
    }

    // MARK: Settings

    private var groups: [(title: String, rows: [Row])] {
        let plain = model.config.meterStyle == .plain, unit = model.config.speedUnit
        return [
            ("Menu bar", [
                choice("display_mode", "Show", \.displayMode),
                choice("meter_style", "Style", \.meterStyle),
                choice("layout", "Layout", \.layout, disabled: !plain),
                choice("label_style", "Labels", \.labelStyle, disabled: !plain),
                choice("widget_color", "Color", \.widgetColor, disabled: !plain),
            ]),
            ("Speeds", [
                choice("speed_unit", "Unit", \.speedUnit),
                choice("speed_scale", "Scale", \.speedScale, options: SpeedScale.allCases.map { ($0, $0.title(unit)) }),
                choice("speed_decimals", "Decimals", \.speedDecimals),
                Row(key: "sample_rate_sec", label: "Refresh", value: model.config.sampleRateSec,
                    options: Config.sampleRates.map { ($0, rateTitle($0)) }) { [model] in
                    if let rate = $0 as? Int, Config.sampleRates.contains(rate) { model.config.sampleRateSec = rate }
                },
                Row(key: "network_adapter", label: "Connection", value: model.config.networkAdapter,
                    options: connections.map { ($0.id, $0.name) }) { [model, connections] value in
                    if let choice = connections.first(where: { $0.id == value as? String }) {
                        model.selectAdapter(choice.id, name: choice.name)
                    }
                },
            ]),
            ("App", [
                choice("test_service", "Speed Test service", \.testService),
                choice("test_server", "Speed Test server", \.testServer),
                choice("test_length", "Speed Test length", \.testLength),
                choice("window_design", "Theme", \.windowDesign),
                // Only the standard window has a light and a dark look.
                choice("theme", "Appearance", \.theme, disabled: true),
                Row(key: "open_at_login", label: "Open at login", value: model.opensAtLogin, error: model.loginError) { [model] in
                    if let on = $0 as? Bool { model.setOpensAtLogin(on) }
                },
                Row(key: "auto_update", label: "Check for updates automatically",
                    value: UpdateService.shared.automaticallyChecks) {
                    if let on = $0 as? Bool { UpdateService.shared.automaticallyChecks = on }
                },
                Row(key: "clear_history", label: "Usage and speed test history", value: false,
                    disabled: model.history == HistoryData(), button: "Clear History…") { _ in },
            ]),
        ]
    }

    private func choice<T: Named & RawRepresentable>(_ key: String, _ label: String, _ path: WritableKeyPath<Config, T>,
                                                     disabled: Bool = false) -> Row where T.RawValue == String {
        choice(key, label, path, options: T.allCases.map { ($0, $0.title) }, disabled: disabled)
    }

    private func choice<T: RawRepresentable>(_ key: String, _ label: String, _ path: WritableKeyPath<Config, T>,
                                             options: [(T, String)], disabled: Bool = false) -> Row where T.RawValue == String {
        Row(key: key, label: label, value: model.config[keyPath: path].rawValue,
            options: options.map { ($0.0.rawValue, $0.1) }, disabled: disabled) { [model] in
            if let raw = $0 as? String, let value = T(rawValue: raw) { model.config[keyPath: path] = value }
        }
    }

    // MARK: History

    private var history: [String: Any] {
        func usage(_ entries: [UsageEntry], _ format: Date.FormatStyle) -> [[String: Any]] {
            entries.map { ["when": $0.start.formatted(format), "down": formatBytes($0.downloadBytes).text,
                           "up": formatBytes($0.uploadBytes).text, "peak": model.format($0.peakDownloadBps).text] }
        }
        func range(_ range: SpeedRange?) -> Any { range.map { "\(mbps($0.lowest)) to \(mbps($0.peak))" } ?? NSNull() }
        let data = model.history
        return [
            "enabled": model.config.historyEnabled, "canClear": data != HistoryData(),
            "hours": usage(data.hours, .dateTime.month().day().hour().minute()),
            "days": usage(data.days, .dateTime.weekday().month().day()),
            "tests": data.tests.map {
                ["when": $0.date.formatted(.dateTime.month().day().hour().minute()),
                 "down": mbps($0.downloadMbps) + " Mbps", "downRange": range($0.downloadRange),
                 "up": mbps($0.uploadMbps) + " Mbps", "upRange": range($0.uploadRange),
                 "ping": "\(Int($0.pingMs.rounded())) ms"]
            },
        ]
    }

    // MARK: About

    private var about: [String: Any] {
        let size = 256
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSApp.applicationIconImage.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.restoreGraphicsState()
        let icon = bitmap.representation(using: .png, properties: [:])?.base64EncodedString() ?? ""
        return ["version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "development",
                "icon": "data:image/png;base64," + icon]
    }
}
