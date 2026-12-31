import Foundation

public struct FormattedSpeed: Equatable {
    public var value: String
    public var unit: String
    public var text: String { value + " " + unit }
}

private let byteUnits = ["B/s", "KB/s", "MB/s", "GB/s"]
private let bitUnits = ["bps", "Kbps", "Mbps", "Gbps"]
private let sizeUnits = ["B", "KB", "MB", "GB", "TB"]

/// Formats a rate. Bytes use 1024 steps and bits use 1000 steps, as in the Windows app.
public func formatSpeed(_ bytesPerSec: Double, unit: SpeedUnit = .bytes,
                        scale: SpeedScale = .auto, decimals: SpeedDecimals = .auto) -> FormattedSpeed {
    unit == .bytes
        ? format(bytesPerSec, step: 1024, units: byteUnits, scale: scale, decimals: decimals)
        : format(bytesPerSec * 8, step: 1000, units: bitUnits, scale: scale, decimals: decimals)
}

/// A rate in at most three digits, for the drawn menu bar styles, which have room for no more.
public struct CompactSpeed: Equatable {
    public var value: String
    /// "", "K", "M" or "G".
    public var prefix: String
    public var isBits: Bool
    public var unit: String { prefix + (isBits ? "bps" : "B/s") }
    /// "14.7 KB/s"
    public var long: String { value + " " + unit }
    /// "14.7K/s", "512B/s" or "14.7Kb"
    public var short: String { value + (isBits ? prefix + "b" : (prefix.isEmpty ? "B" : prefix) + "/s") }
}

public func compactSpeed(_ bytesPerSec: Double, unit: SpeedUnit) -> CompactSpeed {
    let isBits = unit == .bits, step: Double = isBits ? 1000 : 1024
    var value = bytesPerSec.isFinite && bytesPerSec > 0 ? bytesPerSec * (isBits ? 8 : 1) : 0
    var index = 0
    while index < 3 && value >= 999.5 {
        value /= step
        index += 1
    }
    return CompactSpeed(value: fixed(min(value, 999), index == 0 ? 0 : autoDecimals(value)), prefix: ["", "K", "M", "G"][index], isBits: isBits)
}

public func formatBytes(_ bytes: UInt64) -> FormattedSpeed {
    format(Double(bytes), step: 1024, units: sizeUnits, scale: .auto, decimals: .auto)
}

private func format(_ raw: Double, step: Double, units: [String],
                    scale: SpeedScale, decimals: SpeedDecimals) -> FormattedSpeed {
    var value = raw.isFinite && raw > 0 ? raw : 0
    var index = 0

    if let locked = scale.unitIndex {
        index = locked
        value /= pow(step, Double(locked))
        return FormattedSpeed(value: fixed(value, decimals.count ?? autoDecimals(value)), unit: units[index])
    }

    while index < units.count - 1 && value >= step {
        value /= step
        index += 1
    }
    // Carry over when rounding reaches the next unit (1023.9 B/s -> 1.00 KB/s).
    if index < units.count - 1 && rounded(value, decimals.count ?? 0) >= step {
        value /= step
        index += 1
    }
    let places = decimals.count ?? (index == 0 ? 0 : autoDecimals(value))
    return FormattedSpeed(value: fixed(value, places), unit: units[index])
}

private func autoDecimals(_ value: Double) -> Int {
    value < 9.995 ? 2 : value < 99.95 ? 1 : 0
}

private func rounded(_ value: Double, _ places: Int) -> Double {
    let factor = pow(10, Double(places))
    return (value * factor).rounded() / factor
}

private func fixed(_ value: Double, _ places: Int) -> String {
    String(format: "%.\(places)f", rounded(value, places))
}
