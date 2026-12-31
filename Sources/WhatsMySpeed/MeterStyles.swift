import AppKit
import WhatsMySpeedCore

/// The drawn menu bar styles. Each has a fixed width, so the neighbouring items never shift, and is laid out in points
/// from the top left of a 22 point high strip. Rows are 11 points apart; a single row sits in the middle.
func styledMeterImage(config: Config, speed: SpeedSample, recent: [SpeedSample]) -> NSImage? {
    let shows: (down: Bool, up: Bool)
    switch config.displayMode {
    case .hide: return nil
    case .download: shows = (true, false)
    case .upload: shows = (false, true)
    case .both: shows = (true, true)
    }
    let width: CGFloat, template: Bool, draw: (Bool) -> Void
    let both = shows.down && shows.up
    func label(_ bytes: Double) -> CompactSpeed { compactSpeed(bytes, unit: config.speedUnit) }
    let down = label(speed.downloadBps), up = label(speed.uploadBps)

    switch config.meterStyle {
    case .plain: return nil
    case .gauges:
        (width, template) = (59, false)
        draw = { dark in
            if shows.down { drawGauge(y: both ? 0.5 : 6, speed.downloadBps, down, isUpload: false, dark: dark) }
            if shows.up { drawGauge(y: both ? 11.5 : 6, speed.uploadBps, up, isUpload: true, dark: dark) }
        }
    case .trace:
        (width, template) = (92, true)
        draw = { _ in
            drawTraceGrid()
            if shows.up { drawTrace(recent.map(\.uploadBps), "↑" + up.long, baseline: both ? 9.5 : 14.5, direction: -1) }
            if shows.down { drawTrace(recent.map(\.downloadBps), "↓" + down.long, baseline: both ? 21 : 14.5, direction: 1) }
        }
    case .scoreboard:
        (width, template) = (68, false)
        draw = { _ in
            fill(rounded(0, 0, 68, 22, 2), rgb(0x2b4437))
            fill(NSBezierPath(rect: NSRect(x: 13, y: 0, width: 36, height: 22)), rgb(0x14110d))
            if shows.up { drawBulbs(up, y: both ? 1 : 6.5, isUpload: true) }
            if shows.down { drawBulbs(down, y: both ? 12 : 6.5, isUpload: false) }
        }
    case .lcd:
        (width, template) = (84, false)
        draw = { dark in
            let bezel = rounded(0.5, 0.5, 83, 21, 2.5)
            fill(bezel, dark ? rgb(0x0c0e0c) : rgb(0x262a26))
            stroke(bezel, dark ? NSColor(white: 1, alpha: 0.45) : NSColor(white: 0, alpha: 0.5))
            fill(rounded(2, 1.5, 80, 19, 1), rgb(0xb4c1a5))
            fill(NSBezierPath(rect: NSRect(x: 2, y: 1.5, width: 80, height: 1)), NSColor(white: 0, alpha: 0.14))
            if shows.up { drawLCD(up, y: both ? 2 : 6.75, isUpload: true) }
            if shows.down { drawLCD(down, y: both ? 11 : 6.75, isUpload: false) }
        }
    case .racer:
        (width, template) = (92, true)
        draw = { _ in
            if shows.down { drawRacer(speed.downloadBps, down, y: both ? 0 : 4) }
            if shows.up { drawTowline(speed.uploadBps, up, y: both ? 0 : -6) }
        }
    }

    let image = NSImage(size: NSSize(width: width, height: 22), flipped: true) { _ in
        draw(NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark])
            .map { $0 == .darkAqua || $0 == .vibrantDark } ?? false)
        return true
    }
    image.isTemplate = template
    return image
}

// MARK: Dash Gauges

private func drawGauge(y: CGFloat, _ bytes: Double, _ speed: CompactSpeed, isUpload: Bool, dark: Bool) {
    let ink = dark ? rgb(0xf4f1ea) : rgb(0x1c1a17), hot = dark ? rgb(0xffb04a) : rgb(0xc8321a)
    let radius: CGFloat = 9.5
    func point(_ r: CGFloat, _ angle: CGFloat) -> NSPoint { NSPoint(x: 11 + r * cos(angle), y: y + 9.5 - r * sin(angle)) }
    // A long tick for every power of ten from 1 KB/s to 1 GB/s.
    for tick in 0...12 {
        let angle = .pi * (1 - CGFloat(tick) / 12), major = tick % 2 == 0
        stroke(line(point(radius, angle), point(radius - (major ? 3 : 1.75), angle)),
               (tick >= 10 ? hot : ink).withAlphaComponent(major ? 1 : 0.75))
    }
    let angle = .pi * (1 - logScale(bytes, from: 3, decades: 6))
    stroke(line(point(-2, angle), point(radius - 1.5, angle)), hot)
    fill(NSBezierPath(ovalIn: NSRect(x: 9.25, y: y + 7.75, width: 3.5, height: 3.5)), ink)
    drawTriangle(x: 26.5, y: y + 5.5 + (isUpload ? -0.25 : 0.25), height: 4.5, isUpload: isUpload, ink)
    text(speed.value + speed.prefix, right: 58.5, baseline: y + 9.5, .monospacedSystemFont(ofSize: 9, weight: .semibold), ink)
}

// MARK: Trace

private func drawTraceGrid() {
    let center = line(NSPoint(x: 0, y: 11.5), NSPoint(x: 36, y: 11.5))
    center.setLineDash([2, 2], count: 2, phase: 0)
    stroke(center, NSColor(white: 0, alpha: 0.45))
    for x in [9, 18, 27] as [CGFloat] { stroke(line(NSPoint(x: x, y: 0), NSPoint(x: x, y: 22)), NSColor(white: 0, alpha: 0.16)) }
}

/// The newest 40 readings from left to right, moving away from the center line as the speed rises.
private func drawTrace(_ readings: [Double], _ label: String, baseline: CGFloat, direction: CGFloat) {
    let values = Array(repeating: 0, count: max(0, 40 - readings.count)) + readings.suffix(40)
    let path = NSBezierPath()
    path.lineJoinStyle = .round
    for (index, bytes) in values.enumerated() {
        let height = logScale(bytes, from: 2, decades: 7) * 10
        let point = NSPoint(x: CGFloat(index) * 36 / 39, y: ((11 + direction * height) * 2).rounded() / 2)
        if index == 0 { path.move(to: point) } else { path.line(to: point) }
    }
    stroke(path, .black)
    text(label, right: 92, baseline: baseline, .monospacedDigitSystemFont(ofSize: 9, weight: .medium), .black)
}

// MARK: Scoreboard

/// Squared shapes: a diagonal of separate bulbs falls apart on a standard screen, a straight run does not.
private let bulbDigits: [Character: [String]] = [
    "0": [".##.", "#..#", "#..#", "#..#", ".##."], "1": ["..#.", ".##.", "..#.", "..#.", "..#."],
    "2": ["####", "...#", "####", "#...", "####"], "3": ["####", "...#", ".###", "...#", "####"],
    "4": ["#..#", "#..#", "####", "...#", "...#"], "5": ["####", "#...", "####", "...#", "####"],
    "6": ["####", "#...", "####", "#..#", "####"], "7": ["####", "...#", "...#", "...#", "...#"],
    "8": ["####", "#..#", "####", "#..#", "####"], "9": ["####", "#..#", "####", "...#", "####"],
    ".": [".", ".", ".", ".", "#"],
]

private func drawBulbs(_ speed: CompactSpeed, y: CGFloat, isUpload: Bool) {
    let columns = 17, bulb: CGFloat = 1.5
    var lit = Set<[Int]>()
    var column = columns
    for character in speed.value.reversed() {
        guard let shape = bulbDigits[character] else { continue }
        column -= shape[0].count
        for (row, dots) in shape.enumerated() {
            for (offset, dot) in dots.enumerated() where dot == "#" { lit.insert([column + offset, row]) }
        }
        column -= 1
    }
    let on = NSBezierPath(), off = NSBezierPath(), links = NSBezierPath()
    for row in 0..<5 {
        for column in 0..<columns {
            let x = 14.5 + CGFloat(column) * 2, top = y + CGFloat(row) * 2
            let isLit = lit.contains([column, row])
            (isLit ? on : off).appendRect(NSRect(x: x, y: top, width: bulb, height: bulb))
            // Light spilling between lit neighbours holds the strokes together.
            if isLit && lit.contains([column + 1, row]) { links.appendRect(NSRect(x: x + bulb, y: top, width: 0.5, height: bulb)) }
            if isLit && lit.contains([column, row + 1]) { links.appendRect(NSRect(x: x, y: top + bulb, width: bulb, height: 0.5)) }
        }
    }
    let ink = isUpload ? rgb(0xffab3d) : rgb(0xfff3c4)
    fill(off, rgb(0x2a251e))
    fill(links, isUpload ? rgb(0xd18a2e) : rgb(0xd6c997))
    fill(on, ink)
    let arrow: [(CGFloat, CGFloat)] = [(6.5, 0.5), (11, 5), (8, 5), (8, 9), (5, 9), (5, 5), (2, 5)]
    fill(polygon(arrow.map { NSPoint(x: $0.0, y: y + (isUpload ? $0.1 : 9 - $0.1)) }), ink)
    text(speed.prefix + (speed.isBits ? "b" : "B"), left: 51, baseline: y + 8, .systemFont(ofSize: 9, weight: .bold), rgb(0xf4e8c3))
}

// MARK: Pocket LCD

private let segments: [Character: String] = ["0": "abcdef", "1": "bc", "2": "abdeg", "3": "abcdg", "4": "bcfg", "5": "acdfg",
                                             "6": "acdefg", "7": "abc", "8": "abcdefg", "9": "abcdfg"]

private func drawLCD(_ speed: CompactSpeed, y: CGFloat, isUpload: Bool) {
    let ink = rgb(0x1b271d), ghost = ink.withAlphaComponent(0.11)
    let half: CGFloat = 0.6, width: CGFloat = 6, height: CGFloat = 8.5, gap: CGFloat = 0.25
    func across(_ x: CGFloat, _ center: CGFloat) -> NSBezierPath {
        let a = x + half + gap, b = x + width - half - gap
        return polygon([(a, 0), (a + half, -half), (b - half, -half), (b, 0), (b - half, half), (a + half, half)]
            .map { NSPoint(x: $0.0, y: y + center + $0.1) })
    }
    func upright(_ center: CGFloat, _ top: CGFloat, _ bottom: CGFloat) -> NSBezierPath {
        polygon([(0, top), (half, top + half), (half, bottom - half), (0, bottom), (-half, bottom - half), (-half, top + half)]
            .map { NSPoint(x: center + $0.0, y: y + $0.1) })
    }
    let digits = speed.value.filter { $0 != "." }
    let padded = String(repeating: " ", count: max(0, 4 - digits.count)) + digits
    let decimals = speed.value.firstIndex(of: ".").map { speed.value.distance(from: $0, to: speed.value.endIndex) - 1 }
    for (index, digit) in padded.enumerated() {
        let x = 14 + CGFloat(index) * 9, middle = height / 2
        let shapes: [(Character, NSBezierPath)] = [
            ("a", across(x, half)), ("g", across(x, middle)), ("d", across(x, height - half)),
            ("f", upright(x + half, half + gap, middle - gap)), ("b", upright(x + width - half, half + gap, middle - gap)),
            ("e", upright(x + half, middle + gap, height - half - gap)),
            ("c", upright(x + width - half, middle + gap, height - half - gap)),
        ]
        for (name, shape) in shapes { fill(shape, segments[digit]?.contains(name) == true ? ink : ghost) }
        fill(NSBezierPath(rect: NSRect(x: x + width + 1, y: y + height - 1.5, width: 1.5, height: 1.5)),
             decimals == 3 - index ? ink : ghost)
    }
    drawTriangle(x: 6.5, y: y + 4.25, height: 5, isUpload: isUpload, ink)
    // Units are fitted to 21 points, as if printed on the glass. The short "B/s" keeps the same proportions.
    let font = NSFont(name: "AvenirNextCondensed-Bold", size: 9) ?? .systemFont(ofSize: 9, weight: .bold)
    let widest = [speed.unit, speed.isBits ? "Kbps" : "KB/s"].map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max()!
    NSGraphicsContext.saveGraphicsState()
    let fit = NSAffineTransform()
    fit.translateX(by: 57, yBy: 0)
    fit.scaleX(by: 21 / widest, yBy: 1)
    fit.concat()
    text(speed.unit, left: 0, baseline: y + height - 0.2, font, ink)
    NSGraphicsContext.restoreGraphicsState()
}

// MARK: Salt Flats Racer

private let racerFont = NSFont.monospacedSystemFont(ofSize: 8.5, weight: .semibold)

private func drawRacer(_ bytes: Double, _ speed: CompactSpeed, y: CGFloat) {
    drawThinArrow(top: y + 2.5, isUpload: false)
    text(speed.short, right: 46, baseline: y + 9.5, racerFont, .black)
    // The course, with a post at 1 KB/s, 100 KB/s, 10 MB/s and 1 GB/s.
    stroke(line(NSPoint(x: 50, y: y + 12.5), NSPoint(x: 91, y: y + 12.5)), .black)
    for post in 0...3 {
        let x = ((50.5 + CGFloat(post) / 3 * 40) * 2).rounded() / 2
        stroke(line(NSPoint(x: x, y: y + 13), NSPoint(x: x, y: y + 16)), .black)
    }
    let x = ((50 + logScale(bytes, from: 3, decades: 6) * 29) * 2).rounded() / 2
    let body: [(CGFloat, CGFloat)] = [(0, 6.5), (2.5, 6.5), (3.5, 8.5), (9, 9), (12, 10.5), (12, 11.5), (0, 11.5)]
    fill(polygon(body.map { NSPoint(x: x + $0.0, y: y + $0.1) }), .black)
    for wheel in [3, 9.5] as [CGFloat] {
        fill(NSBezierPath(ovalIn: NSRect(x: x + wheel - 1.5, y: y + 9.5, width: 3, height: 3)), .black)
    }
}

private func drawTowline(_ bytes: Double, _ speed: CompactSpeed, y: CGFloat) {
    drawThinArrow(top: y + 13.8, isUpload: true)
    text(speed.short, right: 46, baseline: y + 20.5, racerFont, .black)
    let x = ((50 + logScale(bytes, from: 3, decades: 6) * 36) * 2).rounded() / 2
    if x > 50 {
        let rope = line(NSPoint(x: 50, y: y + 19.5), NSPoint(x: x, y: y + 19.5))
        rope.setLineDash([3, 1.5], count: 2, phase: 0)
        stroke(rope, .black, 1.5)
    }
    fill(polygon([NSPoint(x: x, y: y + 20.5), NSPoint(x: x + 2.5, y: y + 16.5), NSPoint(x: x + 5, y: y + 20.5)]), .black)
}

private func drawThinArrow(top: CGFloat, isUpload: Bool) {
    let points: [(CGFloat, CGFloat)] = isUpload ? [(0.5, 2.7), (3, 0), (5.5, 2.7)] : [(0.5, 3.5), (3, 6.2), (5.5, 3.5)]
    let head = NSBezierPath()
    head.move(to: NSPoint(x: points[0].0, y: top + points[0].1))
    points.dropFirst().forEach { head.line(to: NSPoint(x: $0.0, y: top + $0.1)) }
    stroke(head, .black, 1.2)
    stroke(line(NSPoint(x: 3, y: top), NSPoint(x: 3, y: top + 6.2)), .black, 1.2)
}

// MARK: Drawing helpers

/// Where a speed falls on a scale that starts at 10^`from` bytes a second, 0...1.
private func logScale(_ bytes: Double, from: Double, decades: Double) -> CGFloat {
    guard bytes >= 1 else { return 0 }
    return min(1, max(0, (log10(bytes) - from) / decades))
}

private func rgb(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

private func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: width, height: height), xRadius: radius, yRadius: radius)
}

private func line(_ from: NSPoint, _ to: NSPoint) -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: from)
    path.line(to: to)
    return path
}

private func polygon(_ points: [NSPoint]) -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: points[0])
    points.dropFirst().forEach(path.line)
    path.close()
    return path
}

private func drawTriangle(x: CGFloat, y: CGFloat, height: CGFloat, isUpload: Bool, _ color: NSColor) {
    let tip = isUpload ? y - height / 2 : y + height / 2, base = isUpload ? y + height / 2 : y - height / 2
    fill(polygon([NSPoint(x: x, y: tip), NSPoint(x: x + 3, y: base), NSPoint(x: x - 3, y: base)]), color)
}

private func fill(_ path: NSBezierPath, _ color: NSColor) {
    color.setFill()
    path.fill()
}

private func stroke(_ path: NSBezierPath, _ color: NSColor, _ width: CGFloat = 1) {
    color.setStroke()
    path.lineWidth = width
    path.stroke()
}

private func text(_ string: String, left: CGFloat? = nil, right: CGFloat = 0, baseline: CGFloat, _ font: NSFont, _ color: NSColor) {
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let x = left ?? right - (string as NSString).size(withAttributes: attributes).width
    (string as NSString).draw(at: NSPoint(x: x, y: baseline - font.ascender), withAttributes: attributes)
}
