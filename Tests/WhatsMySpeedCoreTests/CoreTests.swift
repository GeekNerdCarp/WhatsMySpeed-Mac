import XCTest
@testable import WhatsMySpeedCore

final class CoreTests: XCTestCase {
    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "/data.json")
    }

    // Expected values come from the Windows app's network_test.go.
    func testFormatMatchesWindowsApp() {
        XCTAssertEqual(formatSpeed(0).text, "0 B/s")
        XCTAssertEqual(formatSpeed(-5).text, "0 B/s")
        XCTAssertEqual(formatSpeed(.nan).text, "0 B/s")
        XCTAssertEqual(formatSpeed(.infinity).text, "0 B/s")
        XCTAssertEqual(formatSpeed(512).text, "512 B/s")
        XCTAssertEqual(formatSpeed(1023.9).text, "1.00 KB/s")
        XCTAssertEqual(formatSpeed(1024).text, "1.00 KB/s")
        XCTAssertEqual(formatSpeed(10240).text, "10.0 KB/s")
        XCTAssertEqual(formatSpeed(100, unit: .bits).text, "800 bps")
        XCTAssertEqual(formatSpeed(125, unit: .bits).text, "1.00 Kbps")
        XCTAssertEqual(formatSpeed(125_000_000, unit: .bits).text, "1.00 Gbps")
        XCTAssertEqual(formatBytes(3 << 40).text, "3.00 TB")
    }

    func testLockedScaleAndDecimals() {
        XCTAssertEqual(formatSpeed(512 * 1024, scale: .mb).text, "0.50 MB/s")
        XCTAssertEqual(formatSpeed(1536, scale: .auto, decimals: .one).text, "1.5 KB/s")
        XCTAssertEqual(formatSpeed(0, scale: .kb, decimals: .zero).text, "0 KB/s")
    }

    func testMonitorDeltasResetsAndSleep() {
        var time = 100.0
        var counters = ["en0": Counters(received: 5_000_000_000, sent: 1000)]
        let monitor = NetworkMonitor(read: { _ in counters }, now: { time })
        XCTAssertEqual(monitor.sample().downloadBps, 0, "first reading is only a baseline")

        time += 2
        counters["en0"] = Counters(received: 5_000_002_000, sent: 2000)
        counters["en1"] = Counters(received: 999_999, sent: 999_999)
        var sample = monitor.sample()
        XCTAssertEqual(sample.downloadBps, 1000, "a new interface must not add a spike")
        XCTAssertEqual(sample.uploadBps, 500)

        time += 1
        counters = ["en0": Counters(received: 10, sent: 10)]
        XCTAssertEqual(monitor.sample().downloadBytes, 0, "a reset counter must not add a spike")

        time += 3600
        counters["en0"] = Counters(received: 50_000, sent: 50_000)
        XCTAssertEqual(monitor.sample().downloadBytes, 0, "waking from sleep must not add a spike")

        time += 1
        counters["en0"] = Counters(received: 50_100, sent: 50_000)
        sample = monitor.sample()
        XCTAssertEqual(sample.downloadBytes, 100)
    }

    func testConfigSaveAndReloadEveryField() throws {
        let url = temporaryFile()
        var config = Config()
        config.displayMode = .download
        config.speedUnit = .bits
        config.speedScale = .mb
        config.speedDecimals = .two
        config.sampleRateSec = 5
        config.networkAdapter = "en7"
        config.networkAdapterName = "USB LAN"
        config.labelStyle = .words
        config.layout = .compact
        config.theme = .dark
        config.windowDesign = .fiber
        config.testLength = .extended
        config.testServer = .detroit
        config.meterStyle = .trace
        config.mlabAllowed = true
        config.widgetColor = .rose
        config.historyEnabled = false
        for child in Mirror(reflecting: config).children {
            let original = Mirror(reflecting: Config()).children.first { $0.label == child.label }!
            XCTAssertNotEqual("\(child.value)", "\(original.value)", "\(child.label!) is not exercised")
        }
        try config.save(to: url)
        XCTAssertEqual(Config.load(from: url), config)
    }

    func testConfigKeepsGoodFieldsWhenOthersAreBad() throws {
        let json = #"{"speed_unit":"bits","layout":"nonsense","sample_rate_sec":99}"#
        let config = try JSONDecoder().decode(Config.self, from: Data(json.utf8))
        XCTAssertEqual(config.speedUnit, .bits)
        XCTAssertEqual(config.layout, .stackedUp)
        XCTAssertEqual(config.sampleRateSec, 1)
    }

    func testHistoryAggregatesLimitsAndReloads() {
        let url = temporaryFile()
        let store = HistoryStore(url: url)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let sample = SpeedSample(downloadBps: 10, uploadBps: 5, downloadBytes: 10, uploadBytes: 5)
        for hour in 0..<100 {
            store.record(sample, at: start.addingTimeInterval(Double(hour) * 3600))
        }
        let end = start.addingTimeInterval(99 * 3600)
        store.record(sample, at: end)
        store.record(TestRun(date: end, pingMs: 9, jitterMs: 1, downloadMbps: 100, uploadMbps: 50, server: "X"))

        XCTAssertEqual(store.data.hours.count, 72)
        XCTAssertEqual(store.data.hours[0].downloadBytes, 20)
        XCTAssertEqual(store.data.days.map(\.downloadBytes).reduce(0, +), 1010)
        XCTAssertGreaterThan(store.data.hours[0].start, store.data.hours[1].start)
        XCTAssertEqual(HistoryStore(url: url).data, store.data)

        store.clear()
        XCTAssertEqual(HistoryStore(url: url).data, HistoryData())
    }

    func testUnreadableHistoryIsKept() throws {
        let url = temporaryFile()
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("broken".utf8).write(to: url)
        XCTAssertEqual(HistoryStore(url: url).data, HistoryData())
        let kept = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        XCTAssertEqual(kept.count, 1)
        XCTAssertEqual(try String(contentsOf: kept[0], encoding: .utf8), "broken")
    }

    func testThroughputIgnoresWarmup() {
        var meter = ThroughputMeter(duration: 8, warmup: 2)
        var bytes: Int64 = 0
        for tick in 1...80 {
            bytes += tick <= 20 ? 10_000 : 1_250_000 // 100 Mbps once warmed up
            _ = meter.tick(elapsed: Double(tick) * 0.1, bytes: bytes)
        }
        XCTAssertEqual(meter.average, 100, accuracy: 0.5)
    }

    func testRangeCoversDipsAndPeaksAfterWarmup() throws {
        var meter = ThroughputMeter(duration: 15, warmup: 2)
        var bytes: Int64 = 0
        for tick in 1...300 { // 100 Mbps, with three seconds at 40 and three at 200
            let mbps = tick <= 20 ? 1.0 : (100...160).contains(tick) ? 40 : (200...260).contains(tick) ? 200 : 100
            bytes += Int64(mbps * 1e6 / 8 * 0.05)
            _ = meter.tick(elapsed: Double(tick) * 0.05, bytes: bytes)
        }
        let range = try XCTUnwrap(meter.range)
        XCTAssertEqual(range.lowest, 40, accuracy: 2)
        XCTAssertEqual(range.peak, 200, accuracy: 2)
    }

    func testHistoryFromOlderVersionsStillLoads() throws {
        let url = temporaryFile()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let old = #"{"version":1,"days":[],"hours":[],"tests":[{"date":800000000,"downloadMbps":1830,"jitterMs":2.1,"pingMs":26,"server":"Cloudflare","uploadMbps":645}]}"#
        try Data(old.utf8).write(to: url)
        let store = HistoryStore(url: url)
        let loaded = try XCTUnwrap(store.data.tests.first)
        XCTAssertEqual(loaded.downloadMbps, 1830)
        XCTAssertNil(loaded.downloadRange)
        store.record(TestRun(date: Date(), pingMs: 9, jitterMs: 1, downloadMbps: 100, uploadMbps: 50, server: "X",
                             downloadRange: SpeedRange(lowest: 80, peak: 120)))
        store.flush()
        XCTAssertEqual(HistoryStore(url: url).data, store.data)
    }

    func testRateLimitMessageGivesTheRealWait() {
        XCTAssertEqual(rateLimitMessage(retryAfter: 3568),
                       "The speed test server is limiting requests. Try again in 60 minutes.")
        XCTAssertEqual(rateLimitMessage(retryAfter: 20),
                       "The speed test server is limiting requests. Try again in 1 minute.")
        XCTAssertEqual(rateLimitMessage(retryAfter: nil),
                       "The speed test server is limiting requests. Try again later.")
    }

    func testAutomaticServiceOrder() {
        XCTAssertEqual(TestService.automatic.candidates(mlabAllowed: false), [.cloudflare, .apple, .librespeed])
        XCTAssertEqual(TestService.automatic.candidates(mlabAllowed: true), [.cloudflare, .apple, .librespeed, .mlab])
        XCTAssertEqual(TestService.apple.candidates(mlabAllowed: true), [.apple])
    }

    func testServerAndServiceStayInStep() throws {
        var config = Config()
        config.testServer = .columbus
        XCTAssertEqual(config.testService, .mlab)
        config.testServer = .detroit
        XCTAssertEqual(config.testService, .librespeed)
        config.testServer = .automatic
        XCTAssertEqual(config.testService, .librespeed)
        config.testServer = .indianapolis
        config.testService = .cloudflare
        XCTAssertEqual(config.testServer, .automatic)
        let mixed = try JSONDecoder().decode(Config.self, from: Data(#"{"test_service":"apple","test_server":"mlab/Columbus"}"#.utf8))
        XCTAssertEqual(mixed.testService, .apple)
        XCTAssertEqual(mixed.testServer, .automatic)
        for server in TestServer.allCases where server != .automatic {
            XCTAssertFalse(server.city.isEmpty)
            XCTAssertEqual(server.mlabSite != nil, server.service == .mlab, server.rawValue)
        }
    }

    func testNextServiceTakesOver() async throws {
        var tried: [TestService] = []
        let used = try await SpeedTest.firstWorking([.cloudflare, .apple, .librespeed]) { service in
            tried.append(service)
            if service == .cloudflare { throw rateLimitError(3568) }
            return service
        }
        XCTAssertEqual(used, .apple)
        XCTAssertEqual(tried, [.cloudflare, .apple])
        do {
            _ = try await SpeedTest.firstWorking([.cloudflare, .apple]) { service -> Int in
                throw SpeedTestError(message: service.rawValue)
            }
            XCTFail("Should have failed")
        } catch { XCTAssertEqual(error.localizedDescription, "cloudflare") }
    }

    func testOfflineDoesNotTryEveryService() async {
        var tried = 0
        do {
            _ = try await SpeedTest.firstWorking([.cloudflare, .apple]) { _ -> Int in
                tried += 1
                throw URLError(.notConnectedToInternet)
            }
            XCTFail("Should have failed")
        } catch { XCTAssertEqual(tried, 1) }
    }

    func testCompactSpeedNeverPassesThreeDigits() {
        func bytes(_ value: Double) -> String { compactSpeed(value, unit: .bytes).long }
        XCTAssertEqual(bytes(0), "0 B/s")
        XCTAssertEqual(bytes(.nan), "0 B/s")
        XCTAssertEqual(bytes(999), "999 B/s")
        XCTAssertEqual(bytes(1000), "0.98 KB/s")
        XCTAssertEqual(bytes(14.7 * 1024), "14.7 KB/s")
        XCTAssertEqual(bytes(99.96 * 1024), "100 KB/s")
        XCTAssertEqual(bytes(1023 * 1024), "1.00 MB/s")
        XCTAssertEqual(bytes(1e15), "999 GB/s")
        XCTAssertEqual(compactSpeed(125_000, unit: .bits).long, "1.00 Mbps")
        XCTAssertEqual(compactSpeed(512, unit: .bytes).short, "512B/s")
        for power in stride(from: 0.0, to: 11, by: 0.01) {
            XCTAssertLessThanOrEqual(compactSpeed(pow(10, power), unit: .bytes).value.filter(\.isNumber).count, 3)
        }
    }

    func testAppleLiveLine() throws {
        let text = "Downlink: 999.658 Mbps, 1092 RPM - Uplink: 0.000 Mbps, 0 RPM\r\u{1b}[2KDownlink: 1.250 Gbps, 966 RPM - Uplink: 59.073 Mbps, 998 RPM"
        let live = try XCTUnwrap(AppleTest.parse(text))
        XCTAssertEqual(live.download, 1250, accuracy: 0.01)
        XCTAssertEqual(live.upload, 59.073, accuracy: 0.001)
        XCTAssertNil(AppleTest.parse("==== SUMMARY ===="))
    }

    func testLibreSpeedServerAddress() throws {
        let json = #"{"name":"Detroit, Michigan (RackGenius)","server":"//a.example/backend","dlURL":"garbage.php","ulURL":"empty.php","pingURL":"empty.php"}"#
        let endpoint = try XCTUnwrap(JSONDecoder().decode(LibreSpeedServer.self, from: Data(json.utf8)).endpoint)
        XCTAssertEqual(endpoint.name, "LibreSpeed (Detroit, Michigan)")
        XCTAssertEqual(endpoint.download.absoluteString, "https://a.example/backend/garbage.php?ckSize=100")
    }

    /// Settings saved with a theme that was later removed fall back to the standard window and keep everything else.
    func testRemovedThemeFallsBack() throws {
        for removed in ["scoreboard", "salt-flats", "grand-tourer", "field-guide", "quiz-show"] {
            let json = #"{"window_design":"\#(removed)","speed_unit":"bits"}"#
            let config = try JSONDecoder().decode(Config.self, from: Data(json.utf8))
            XCTAssertEqual(config.windowDesign, .standard)
            XCTAssertEqual(config.speedUnit, .bits)
        }
    }

    func testPingStatistics() {
        XCTAssertEqual(median([3, 1, 2]), 2)
        XCTAssertEqual(median([4, 1, 2, 3]), 2.5)
        XCTAssertEqual(jitter([10, 12, 9]), 2.5)
    }

    func testServerTimeIsReadFromHeader() {
        let header = #"cfSpeedEdge;dur=4, cfSpeedWorker;dur=71.5, cfL4;desc="?proto=TCP&rtt=31722&dur=9""#
        XCTAssertEqual(serverProcessingMs(header), 75.5)
        XCTAssertEqual(serverProcessingMs(""), 0)
    }

    /// Uses real bandwidth, so it only runs when asked: LIVE_SPEED_TEST=1 swift test
    func testLiveSpeedTest() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE_SPEED_TEST"] == "1")
        let service = TestService(rawValue: ProcessInfo.processInfo.environment["SERVICE"] ?? "cloudflare")!
        let server = TestServer(rawValue: ProcessInfo.processInfo.environment["SERVER"] ?? "automatic")!
        var updates: [TestProgress] = []
        let result = try await SpeedTest(service: server.service ?? service, server: server).run { updates.append($0) }
        print("LIVE updates", updates.count, updates.enumerated().filter { $0.offset % 25 == 0 }.map {
            "\($0.element.phase) \(Int($0.element.fraction * 100))% \(Int($0.element.phase == .upload ? $0.element.uploadMbps ?? 0 : $0.element.downloadMbps ?? 0))" })
        print("LIVE", result)
        XCTAssertGreaterThan(result.downloadMbps ?? 0, 0)
        XCTAssertGreaterThan(result.uploadMbps ?? 0, 0)
    }

    func testAutomaticModeSkipsLoopbackAndVPN() throws {
        let counters = readCounters(target: "")
        try XCTSkipIf(counters.isEmpty, "no active connection")
        XCTAssertNil(counters["lo0"])
        XCTAssertTrue(counters.keys.allSatisfy { !$0.hasPrefix("utun") })
    }
}
