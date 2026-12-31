import Foundation

public struct UsageEntry: Codable, Equatable, Identifiable {
    public var start: Date
    public var downloadBytes: UInt64 = 0
    public var uploadBytes: UInt64 = 0
    public var peakDownloadBps = 0.0
    public var peakUploadBps = 0.0
    public var id: Date { start }
}

/// The slowest and fastest moments of a test in Mbps, after its warm-up.
public struct SpeedRange: Codable, Equatable {
    public var lowest: Double
    public var peak: Double

    public init(lowest: Double, peak: Double) {
        self.lowest = lowest
        self.peak = peak
    }
}

public struct TestRun: Codable, Equatable, Identifiable {
    public var date: Date
    public var pingMs: Double
    public var jitterMs: Double
    public var downloadMbps: Double
    public var uploadMbps: Double
    public var server: String
    /// Missing from tests saved before version 1.2.
    public var downloadRange: SpeedRange?
    public var uploadRange: SpeedRange?
    public var id: Date { date }

    public init(date: Date, pingMs: Double, jitterMs: Double, downloadMbps: Double, uploadMbps: Double, server: String,
                downloadRange: SpeedRange? = nil, uploadRange: SpeedRange? = nil) {
        self.date = date
        self.pingMs = pingMs
        self.jitterMs = jitterMs
        self.downloadMbps = downloadMbps
        self.uploadMbps = uploadMbps
        self.server = server
        self.downloadRange = downloadRange
        self.uploadRange = uploadRange
    }
}

/// Hourly and daily usage plus speed test results, newest first.
public struct HistoryData: Codable, Equatable {
    public var version = 1
    public var hours: [UsageEntry] = []
    public var days: [UsageEntry] = []
    public var tests: [TestRun] = []

    public init() {}

    public func today(_ now: Date = Date()) -> UsageEntry {
        let start = Calendar.current.startOfDay(for: now)
        return days.first { $0.start == start } ?? UsageEntry(start: start)
    }
}

public final class HistoryStore {
    public private(set) var data = HistoryData()
    private let url: URL
    private var dirty = false
    private var lastFlush = Date()

    public init(url: URL) {
        self.url = url
        guard let raw = try? Data(contentsOf: url) else { return }
        do {
            data = try JSONDecoder().decode(HistoryData.self, from: raw)
        } catch {
            // Keep an unreadable file instead of overwriting it.
            let backup = url.appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970))")
            try? FileManager.default.moveItem(at: url, to: backup)
        }
    }

    public func record(_ sample: SpeedSample, at now: Date = Date()) {
        guard sample.downloadBytes > 0 || sample.uploadBytes > 0 else { return }
        let calendar = Calendar.current
        let hour = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        Self.add(sample, to: &data.hours, start: hour, limit: 72)
        Self.add(sample, to: &data.days, start: calendar.startOfDay(for: now), limit: 90)
        dirty = true
    }

    private static func add(_ sample: SpeedSample, to entries: inout [UsageEntry], start: Date, limit: Int) {
        let index: Int
        if let found = entries.firstIndex(where: { $0.start == start }) {
            index = found
        } else {
            index = entries.firstIndex { $0.start < start } ?? entries.endIndex
            entries.insert(UsageEntry(start: start), at: index)
        }
        entries[index].downloadBytes += sample.downloadBytes
        entries[index].uploadBytes += sample.uploadBytes
        entries[index].peakDownloadBps = max(entries[index].peakDownloadBps, sample.downloadBps)
        entries[index].peakUploadBps = max(entries[index].peakUploadBps, sample.uploadBps)
        entries = Array(entries.prefix(limit))
    }

    public func record(_ run: TestRun) {
        data.tests = Array(([run] + data.tests).prefix(50))
        dirty = true
        flush()
    }

    public func clear() {
        data = HistoryData()
        dirty = true
        flush()
    }

    public func flushIfDue(_ now: Date = Date()) {
        if now.timeIntervalSince(lastFlush) >= 30 { flush() }
    }

    public func flush() {
        lastFlush = Date()
        guard dirty else { return }
        do {
            try writeJSON(data, to: url)
            dirty = false
        } catch {
            NSLog("WhatsMySpeed: could not save history: \(error.localizedDescription)")
        }
    }
}
