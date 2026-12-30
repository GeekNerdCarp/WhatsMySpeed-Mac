import AppKit
import WhatsMySpeedCore

/// Draws the menu bar readout. Columns are sized from the widest usual value so the
/// neighbouring menu bar items do not shift every second.
func meterImage(config: Config, download: FormattedSpeed, upload: FormattedSpeed) -> NSImage? {
    let rows: [(isDownload: Bool, speed: FormattedSpeed)]
    switch (config.displayMode, config.layout) {
    case (.hide, _): return nil
    case (.download, _): rows = [(true, download)]
    case (.upload, _): rows = [(false, upload)]
    case (.both, .stackedDown), (.both, .inline): rows = [(true, download), (false, upload)]
    case (.both, _): rows = [(false, upload), (true, download)]
    }
    let sideBySide = config.layout == .inline
    let compact = config.layout == .compact
    let stacked = rows.count > 1 && !sideBySide
    let font = NSFont.monospacedDigitSystemFont(ofSize: stacked ? 9.5 : 12.5, weight: stacked ? .semibold : .medium)

    func width(_ text: String) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }
    // Compact shortens "MB/s" to "M" to save space.
    func unit(_ text: String) -> String {
        guard compact else { return text }
        return config.speedUnit == .bytes ? text.replacingOccurrences(of: "B/s", with: "").nonEmpty("B")
                                          : text.replacingOccurrences(of: "bps", with: "").nonEmpty("b")
    }
    let unitSamples = config.speedUnit == .bytes ? ["B/s", "KB/s", "MB/s"] : ["bps", "Kbps", "Mbps"]
    let labels = rows.map { config.labelStyle.text(isDownload: $0.isDownload) }
    let labelWidth = labels.map(width).max()!
    let valueWidth = (rows.map(\.speed.value) + ["8888"]).map(width).max()!
    let unitWidth = (rows.map(\.speed.unit) + unitSamples).map { width(unit($0)) }.max()!
    let labelGap: CGFloat = 3, unitGap: CGFloat = compact ? 1 : 3, itemGap: CGFloat = 9
    let itemWidth = labelWidth + labelGap + valueWidth + unitGap + unitWidth
    let size = NSSize(width: sideBySide ? itemWidth * CGFloat(rows.count) + itemGap * CGFloat(rows.count - 1) : itemWidth,
                      height: 22)
    let lineHeight: CGFloat = 10.5

    let image = NSImage(size: size, flipped: true) { _ in
        for (index, row) in rows.enumerated() {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: config.widgetColor.color(isDownload: row.isDownload) ?? .black,
            ]
            let textHeight = font.ascender - font.descender
            let x = sideBySide ? CGFloat(index) * (itemWidth + itemGap) : 0
            let y = stacked
                ? (size.height - 2 * lineHeight) / 2 + CGFloat(index) * lineHeight + (lineHeight - textHeight) / 2
                : (size.height - textHeight) / 2
            func draw(_ text: String, at x: CGFloat) {
                (text as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: attributes)
            }
            draw(labels[index], at: x)
            let valueEnd = x + labelWidth + labelGap + valueWidth
            draw(row.speed.value, at: valueEnd - width(row.speed.value))
            draw(unit(row.speed.unit), at: valueEnd + unitGap)
        }
        return true
    }
    // Template images take the menu bar's color, including on tinted and dark wallpapers.
    image.isTemplate = config.widgetColor == .auto
    return image
}

private extension String {
    func nonEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
