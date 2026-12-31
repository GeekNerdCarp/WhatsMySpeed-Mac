import AppKit
import WhatsMySpeedCore

/// Names shared by the menu and the settings window.
protocol Named: CaseIterable, Hashable { var title: String { get } }

extension DisplayMode: Named {
    var title: String {
        switch self {
        case .both: return "Download and Upload"
        case .download: return "Download Only"
        case .upload: return "Upload Only"
        case .hide: return "Icon Only"
        }
    }
}

extension SpeedUnit: Named {
    var title: String { self == .bytes ? "Bytes (MB/s)" : "Bits (Mbps)" }
}

extension LabelStyle: Named {
    var title: String {
        switch self {
        case .arrows: return "Arrows"
        case .ud: return "U / D"
        case .words: return "Up / Down"
        }
    }
    func text(isDownload: Bool) -> String {
        switch self {
        case .arrows: return isDownload ? "↓" : "↑"
        case .ud: return isDownload ? "D" : "U"
        case .words: return isDownload ? "Down" : "Up"
        }
    }
}

extension MeterLayout: Named {
    var title: String {
        switch self {
        case .stackedUp: return "Stacked, Upload First"
        case .stackedDown: return "Stacked, Download First"
        case .inline: return "Side by Side"
        case .compact: return "Compact"
        }
    }
}

extension MeterStyle: Named {
    var title: String {
        switch self {
        case .plain: return "Plain Text"
        case .gauges: return "Dash Gauges"
        case .trace: return "Trace"
        case .lcd: return "Pocket LCD"
        case .racer: return "Salt Flats Racer"
        }
    }
}

extension TestService: Named {
    var title: String {
        switch self {
        case .automatic: return "Automatic"
        case .cloudflare: return "Cloudflare"
        case .apple: return "Apple"
        case .librespeed: return "LibreSpeed"
        case .mlab: return "M-Lab (publishes your IP address)"
        }
    }
}

extension TestServer: Named {
    var title: String {
        switch service {
        case .librespeed: return "\(name) (LibreSpeed)"
        case .mlab: return "\(name) (M-Lab)"
        default: return "Automatic"
        }
    }
}

extension TestLength: Named {
    var title: String { "\(rawValue.capitalized) (\(Int(phaseSeconds)) seconds each way)" }
}

extension WindowDesign: Named {
    var title: String { rawValue.split(separator: "-").map(\.capitalized).joined(separator: " ") }
}

extension ThemeMode: Named {
    var title: String { rawValue.capitalized }
    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .dark: return NSAppearance(named: .darkAqua)
        case .light: return NSAppearance(named: .aqua)
        }
    }
}

extension SpeedDecimals: Named {
    var title: String {
        switch self {
        case .auto: return "Automatic"
        case .zero: return "0"
        case .one: return "0.1"
        case .two: return "0.12"
        }
    }
}

extension SpeedScale {
    func title(_ unit: SpeedUnit) -> String {
        switch self {
        case .auto: return "Automatic"
        case .kb: return unit == .bytes ? "KB/s" : "Kbps"
        case .mb: return unit == .bytes ? "MB/s" : "Mbps"
        case .gb: return unit == .bytes ? "GB/s" : "Gbps"
        }
    }
}

extension MeterColor: Named {
    var title: String {
        switch self {
        case .auto: return "Match Menu Bar"
        case .brand: return "Cyan and Lime"
        default: return rawValue.capitalized
        }
    }
    /// nil follows the menu bar's own text color.
    func color(isDownload: Bool) -> NSColor? {
        switch self {
        case .auto: return nil
        case .brand: return isDownload ? .systemCyan : .systemGreen
        case .cyan: return .systemCyan
        case .lime: return .systemGreen
        case .amber: return .systemOrange
        case .rose: return .systemPink
        }
    }
}

func rateTitle(_ seconds: Int) -> String { seconds == 1 ? "Every Second" : "Every \(seconds) Seconds" }
