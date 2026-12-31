import Foundation

public enum DisplayMode: String, Codable, CaseIterable { case both, download, upload, hide }
public enum SpeedUnit: String, Codable, CaseIterable { case bytes, bits }
public enum LabelStyle: String, Codable, CaseIterable { case arrows, ud, words }
public enum MeterLayout: String, Codable, CaseIterable {
    case stackedUp = "stacked_up", stackedDown = "stacked_down", inline, compact
}
/// How the menu bar readout looks. Plain is text that follows the layout, label, color and number settings.
public enum MeterStyle: String, Codable, CaseIterable { case plain, gauges, trace, lcd, racer }
public enum ThemeMode: String, Codable, CaseIterable { case system, dark, light }
/// How long a speed test measures download, and then upload.
public enum TestLength: String, Codable, CaseIterable {
    case quick, standard, extended
    public var phaseSeconds: Double {
        switch self {
        case .quick: return 8
        case .standard: return 15
        case .extended: return 30
        }
    }
    /// Shown before a test. The data figures are for a connection of about 1 Gbps.
    public var note: String {
        let (seconds, data): (Int, String)
        switch self {
        case .quick: (seconds, data) = (20, "2 GB")
        case .standard: (seconds, data) = (35, "3.5 GB")
        case .extended: (seconds, data) = (65, "7 GB")
        }
        return "Takes about \(seconds) seconds and can use \(data) or more on a fast connection."
    }
}

/// How the Speed Test window looks. Every case but standard has a page in Themes with the same name.
public enum WindowDesign: String, Codable, CaseIterable {
    case standard, testBench = "test-bench", fiber, silicon, clearShell = "clear-shell"
    case roseWindow = "rose-window", supercell, oneBit = "one-bit", aluminum
}
public enum MeterColor: String, Codable, CaseIterable { case auto, brand, cyan, lime, amber, rose }

public enum SpeedScale: String, Codable, CaseIterable {
    case auto, kb, mb, gb
    var unitIndex: Int? {
        switch self {
        case .auto: return nil
        case .kb: return 1
        case .mb: return 2
        case .gb: return 3
        }
    }
}

public enum SpeedDecimals: String, Codable, CaseIterable {
    case auto, zero = "0", one = "1", two = "2"
    var count: Int? { Int(rawValue) }
}

public struct Config: Codable, Equatable {
    public static let sampleRates = [1, 2, 3, 5]

    public var displayMode = DisplayMode.both
    public var speedUnit = SpeedUnit.bytes
    public var speedScale = SpeedScale.auto
    public var speedDecimals = SpeedDecimals.auto
    public var sampleRateSec = 1
    /// BSD interface name such as "en0"; empty tracks every physical connection.
    public var networkAdapter = ""
    public var networkAdapterName = ""
    public var labelStyle = LabelStyle.arrows
    public var layout = MeterLayout.stackedUp
    public var theme = ThemeMode.system
    public var windowDesign = WindowDesign.standard
    public var meterStyle = MeterStyle.plain
    public var testLength = TestLength.standard
    /// A chosen server belongs to one service, so changing either keeps the other in step.
    public var testService = TestService.automatic {
        didSet { if let service = testServer.service, service != testService { testServer = .automatic } }
    }
    public var testServer = TestServer.automatic {
        didSet { if let service = testServer.service, service != testService { testService = service } }
    }
    /// The user agreed that M-Lab publishes their IP address with each result.
    public var mlabAllowed = false
    public var widgetColor = MeterColor.auto
    public var historyEnabled = true

    enum CodingKeys: String, CodingKey {
        case displayMode = "display_mode", speedUnit = "speed_unit", speedScale = "speed_scale"
        case speedDecimals = "speed_decimals", sampleRateSec = "sample_rate_sec"
        case networkAdapter = "network_adapter", networkAdapterName = "network_adapter_name"
        case labelStyle = "label_style", layout, theme, widgetColor = "widget_color"
        case windowDesign = "window_design", testLength = "test_length"
        case meterStyle = "meter_style", testService = "test_service", testServer = "test_server", mlabAllowed = "mlab_allowed"
        case historyEnabled = "history_enabled"
    }

    public init() {}

    /// A missing or unknown field falls back to its default without losing the others.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decode(T.self, forKey: key)) ?? fallback
        }
        displayMode = read(.displayMode, displayMode)
        speedUnit = read(.speedUnit, speedUnit)
        speedScale = read(.speedScale, speedScale)
        speedDecimals = read(.speedDecimals, speedDecimals)
        sampleRateSec = read(.sampleRateSec, sampleRateSec)
        if !Self.sampleRates.contains(sampleRateSec) { sampleRateSec = 1 }
        networkAdapter = read(.networkAdapter, networkAdapter)
        networkAdapterName = read(.networkAdapterName, networkAdapterName)
        labelStyle = read(.labelStyle, labelStyle)
        layout = read(.layout, layout)
        theme = read(.theme, theme)
        meterStyle = read(.meterStyle, meterStyle)
        testLength = read(.testLength, testLength)
        testService = read(.testService, testService)
        testServer = read(.testServer, testServer)
        if let service = testServer.service, service != testService { testServer = .automatic }
        mlabAllowed = read(.mlabAllowed, mlabAllowed)
        windowDesign = read(.windowDesign, windowDesign)
        widgetColor = read(.widgetColor, widgetColor)
        historyEnabled = read(.historyEnabled, historyEnabled)
    }

    public static func load(from url: URL) -> Config {
        guard let data = try? Data(contentsOf: url) else { return Config() }
        return (try? JSONDecoder().decode(Config.self, from: data)) ?? Config()
    }

    public func save(to url: URL) throws { try writeJSON(self, to: url) }
}

func writeJSON<T: Encodable>(_ value: T, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(value).write(to: url, options: .atomic)
}
