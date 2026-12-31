import Foundation

public enum TestPhase: Equatable { case ping, download, upload, done }

public struct TestProgress {
    public var phase = TestPhase.ping
    /// Progress through the current phase, 0...1.
    public var fraction = 0.0
    public var pingMs: Double?
    public var jitterMs: Double?
    public var downloadMbps: Double?
    public var uploadMbps: Double?
    /// Set when a phase finishes.
    public var downloadRange: SpeedRange?
    public var uploadRange: SpeedRange?
    public var server = "Cloudflare"
    /// How long the download phase lasts, and the upload phase the same.
    public var phaseSeconds = 8.0
    public init() {}
}

public struct SpeedTestError: LocalizedError {
    public var message: String
    /// Set when the server asks for a wait, in seconds.
    public var retryAfter: Double?
    public var errorDescription: String? { message }
}

/// Where a test over plain HTTPS sends its requests.
struct TestEndpoint {
    var name: String
    let ping, download, upload: URL
    /// LibreSpeed's servers accept up to 20 MB at a time.
    var uploadBytes = 20_000_000

    static let cloudflare = TestEndpoint(name: "Cloudflare", ping: URL(string: SpeedTest.base + "/__down?bytes=0")!,
                                         download: URL(string: SpeedTest.base + "/__down?bytes=75000000")!,
                                         upload: URL(string: SpeedTest.base + "/__up")!, uploadBytes: 24_000_000)
}

/// Runs a speed test with one service. URLSession applies the Mac's proxy settings.
public struct SpeedTest {
    public var service = TestService.cloudflare
    public var server = TestServer.automatic
    public var phaseSeconds = 8.0
    public var warmupSeconds = 2.0
    public var gapSeconds = 1.5
    static let base = "https://speed.cloudflare.com"
    static let pingCount = 8
    static let streams = 4

    public init(service: TestService = .cloudflare, server: TestServer = .automatic, phaseSeconds: Double = 8) {
        self.service = service
        self.server = server
        self.phaseSeconds = phaseSeconds
    }

    public func run(onProgress: @escaping (TestProgress) -> Void) async throws -> TestProgress {
        switch service {
        case .automatic, .cloudflare: return try await run(.cloudflare, onProgress)
        case .apple: return try await runApple(onProgress)
        case .mlab: return try await runMLab(onProgress)
        case .librespeed:
            var progress = TestProgress()
            progress.server = "LibreSpeed"
            progress.phaseSeconds = phaseSeconds
            onProgress(progress)
            var failure: Error = server == .automatic
                ? SpeedTestError(message: "No LibreSpeed server is available right now.") : server.unavailable
            for endpoint in try await LibreSpeed.nearest(server).prefix(3) {
                do { return try await run(endpoint, onProgress) } catch {
                    try Task.checkCancellation()
                    failure = error
                }
            }
            throw failure
        }
    }

    private func run(_ endpoint: TestEndpoint, _ onProgress: @escaping (TestProgress) -> Void) async throws -> TestProgress {
        var progress = TestProgress()
        progress.server = endpoint.name
        progress.phaseSeconds = phaseSeconds
        onProgress(progress)

        try await measurePing(endpoint) { ping, jitter, server, fraction in
            progress.pingMs = ping
            progress.jitterMs = jitter
            progress.server = server
            progress.fraction = fraction
            onProgress(progress)
        }
        try await pause()

        progress.phase = .download
        progress.fraction = 0
        (progress.downloadMbps, progress.downloadRange) = try await measure(endpoint, upload: false) { fraction, mbps in
            progress.fraction = fraction
            progress.downloadMbps = mbps
            onProgress(progress)
        }
        onProgress(progress)
        try await pause()

        progress.phase = .upload
        progress.fraction = 0
        (progress.uploadMbps, progress.uploadRange) = try await measure(endpoint, upload: true) { fraction, mbps in
            progress.fraction = fraction
            progress.uploadMbps = mbps
            onProgress(progress)
        }
        progress.phase = .done
        progress.fraction = 1
        onProgress(progress)
        return progress
    }

    private func pause() async throws {
        try await Task.sleep(nanoseconds: UInt64(gapSeconds * 1e9))
    }

    private func measurePing(_ endpoint: TestEndpoint, _ update: (Double, Double, String, Double) -> Void) async throws {
        let session = URLSession(configuration: Self.sessionConfiguration)
        defer { session.invalidateAndCancel() }
        let url = endpoint.ping
        var server = endpoint.name
        var samples: [Double] = []
        var coldRetries = 0
        var warmedUp = false

        while samples.count < Self.pingCount {
            let timing = TimingDelegate()
            let started = Date()
            let (_, response) = try await session.data(from: url, delegate: timing)
            let total = Date().timeIntervalSince(started)
            let http = response as? HTTPURLResponse
            if http?.statusCode == 429 {
                throw rateLimitError(http?.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init))
            }
            if let status = http?.statusCode, status >= 400 {
                throw SpeedTestError(message: "The speed test server replied with HTTP \(status).")
            }
            // The first request pays for DNS, TCP and TLS, so it is not a latency sample.
            if !warmedUp {
                warmedUp = true
                if endpoint.name == "Cloudflare", let pop = http?.value(forHTTPHeaderField: "CF-RAY")?.split(separator: "-").last {
                    server = "Cloudflare (\(pop))"
                }
                continue
            }
            if !timing.reused && coldRetries < 2 {
                coldRetries += 1
                continue
            }
            let serverMs = serverProcessingMs(http?.value(forHTTPHeaderField: "Server-Timing") ?? "")
            samples.append(max(0, (timing.duration ?? total) * 1000 - serverMs))
            update(median(samples), jitter(samples), server, Double(samples.count) / Double(Self.pingCount))
        }
    }

    private func measure(_ endpoint: TestEndpoint, upload: Bool, _ update: (Double, Double) -> Void) async throws -> (Double, SpeedRange?) {
        let counter = ByteCounter()
        var workers: [StreamWorker] = []
        defer { workers.forEach { $0.stop() } }
        func addStreams(_ count: Int, stagger: Double) {
            for i in 0..<count {
                let worker = StreamWorker(endpoint, upload: upload, counter: counter)
                workers.append(worker)
                worker.start(after: Double(i) * stagger)
            }
        }
        addStreams(Self.streams, stagger: 0.04)

        var meter = ThroughputMeter(duration: phaseSeconds, warmup: warmupSeconds)
        let start = DispatchTime.now().uptimeNanoseconds
        while true {
            try await Task.sleep(nanoseconds: 50_000_000)
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
            let bytes = counter.value
            let rate = meter.tick(elapsed: elapsed, bytes: bytes)
            if elapsed >= phaseSeconds { break }
            update(elapsed / phaseSeconds, meter.shown)

            // With some streams refused, the rest would report a speed that is too low.
            let failures = workers.compactMap(\.failure)
            if let limited = failures.first(where: { $0.retryAfter != nil }) { throw limited }
            if failures.count == workers.count { throw failures[0] }
            // Fast links need more parallel connections to fill.
            if workers.count == Self.streams && elapsed >= 0.5 && rate >= 400 {
                addStreams(4, stagger: 0)
            } else if workers.count == Self.streams + 4 && elapsed >= 0.9 && rate >= 2000 {
                addStreams(4, stagger: 0)
            }
        }
        guard counter.value > 0 else {
            throw SpeedTestError(message: upload ? "No data could be uploaded." : "No data was downloaded.")
        }
        return (meter.average, meter.range)
    }

    /// The live figures are running averages, so there is no lowest or peak speed to report.
    /// The macOS network test has no jitter figure, so ping and jitter are measured first, with the small file it uses itself.
    private func runApple(_ onProgress: @escaping (TestProgress) -> Void) async throws -> TestProgress {
        var progress = TestProgress()
        progress.server = "Apple"
        progress.phaseSeconds = phaseSeconds
        onProgress(progress)
        let small = URL(string: "https://mensura.cdn-apple.com/api/v1/gm/small")!
        try await measurePing(TestEndpoint(name: "Apple", ping: small, download: small, upload: small)) { ping, jitter, _, fraction in
            progress.pingMs = ping
            progress.jitterMs = jitter
            progress.fraction = fraction
            onProgress(progress)
        }

        let test = AppleTest()
        defer { test.stop() }
        try test.start(phaseSeconds: phaseSeconds)
        progress.phase = .download
        progress.fraction = 0
        var glide = Glide()
        let start = Date()
        var phaseStart = start
        while test.isRunning {
            try await Task.sleep(nanoseconds: 50_000_000)
            guard Date().timeIntervalSince(start) < phaseSeconds * 2 + 20 else {
                throw SpeedTestError(message: "Apple's network test did not finish.")
            }
            let live = test.live ?? (0, 0)
            if progress.phase == .download && live.upload > 0 {
                progress.downloadMbps = live.download
                progress.fraction = 1
                onProgress(progress)
                (progress.phase, glide, phaseStart) = (.upload, Glide(), Date())
            }
            let elapsed = Date().timeIntervalSince(phaseStart)
            let rate = progress.phase == .download ? live.download : live.upload
            glide.move(to: rate, step: 0.05)
            progress.fraction = min(1, elapsed / phaseSeconds)
            if progress.phase == .download { progress.downloadMbps = glide.value } else { progress.uploadMbps = glide.value }
            onProgress(progress)
        }
        let result = try test.finish()
        progress.downloadMbps = result.dl_throughput / 1e6
        progress.uploadMbps = result.ul_throughput / 1e6
        return finish(&progress, onProgress)
    }

    private func runMLab(_ onProgress: @escaping (TestProgress) -> Void) async throws -> TestProgress {
        var progress = TestProgress()
        progress.server = "M-Lab"
        progress.phaseSeconds = phaseSeconds
        onProgress(progress)
        var failure: Error = SpeedTestError(message: "M-Lab has no test server available right now.")
        for server in try await NDTStream.nearest(self.server) {
            guard let download = server.urls["wss:///ndt/v7/download"].flatMap(URL.init),
                  let upload = server.urls["wss:///ndt/v7/upload"].flatMap(URL.init) else { continue }
            if let city = self.server == .automatic ? server.location?.city : self.server.name, !city.isEmpty { progress.server = "M-Lab (\(city))" }
            do {
                progress.phase = .download
                (progress.downloadMbps, progress.downloadRange) = try await stream(download, upload: false) { fraction, mbps, latency in
                    progress.fraction = fraction
                    progress.downloadMbps = mbps
                    progress.pingMs = latency?.ping
                    progress.jitterMs = latency?.jitter
                    onProgress(progress)
                }
                progress.phase = .upload
                progress.fraction = 0
                (progress.uploadMbps, progress.uploadRange) = try await stream(upload, upload: true) { fraction, mbps, _ in
                    progress.fraction = fraction
                    progress.uploadMbps = mbps
                    onProgress(progress)
                }
                return finish(&progress, onProgress)
            } catch {
                try Task.checkCancellation()
                failure = error
            }
        }
        throw failure
    }

    private func finish(_ progress: inout TestProgress, _ onProgress: (TestProgress) -> Void) -> TestProgress {
        progress.phase = .done
        progress.fraction = 1
        onProgress(progress)
        return progress
    }

    private func stream(_ url: URL, upload: Bool,
                        _ update: (Double, Double, (ping: Double, jitter: Double)?) -> Void) async throws -> (Double, SpeedRange?) {
        let stream = NDTStream(url: url, upload: upload)
        defer { stream.stop() }
        let asked = Date()
        while !stream.isOpen {
            try await Task.sleep(nanoseconds: 20_000_000)
            if stream.isClosed || Date().timeIntervalSince(asked) > 10 {
                throw SpeedTestError(message: "M-Lab's test server did not accept the connection.")
            }
        }
        var meter = ThroughputMeter(duration: phaseSeconds, warmup: warmupSeconds)
        let start = DispatchTime.now().uptimeNanoseconds
        var elapsed = 0.0
        // The server ends the test itself after about 10 seconds.
        while elapsed < phaseSeconds && !stream.isClosed {
            try await Task.sleep(nanoseconds: 50_000_000)
            elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
            if stream.isClosed { break }
            _ = meter.tick(elapsed: elapsed, bytes: stream.counter.value)
            update(min(1, elapsed / phaseSeconds), meter.shown, stream.latency)
        }
        guard stream.counter.value > 0, elapsed >= phaseSeconds * 0.8 else {
            throw SpeedTestError(message: "The connection to M-Lab's test server was lost.")
        }
        return (meter.average, meter.range)
    }

    static var sessionConfiguration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        configuration.httpAdditionalHeaders = ["User-Agent": "WhatsMySpeed-macOS", "Accept-Encoding": "identity"]
        return configuration
    }
}

func median(_ values: [Double]) -> Double {
    guard !values.isEmpty else { return 0 }
    let sorted = values.sorted()
    let middle = sorted.count / 2
    return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
}

/// Time Cloudflare spent producing the reply, which would otherwise be counted as latency.
/// Parses headers such as "cfSpeedEdge;dur=4, cfSpeedWorker;dur=71, cfL4;desc=...".
func serverProcessingMs(_ header: String) -> Double {
    header.split(separator: ",").reduce(0) { total, entry in
        let parts = entry.split(separator: ";")
        guard let duration = parts.dropFirst().first(where: { $0.hasPrefix("dur=") }) else { return total }
        return total + (Double(duration.dropFirst(4)) ?? 0)
    }
}

/// Mean difference between consecutive samples.
func jitter(_ values: [Double]) -> Double {
    guard values.count > 1 else { return 0 }
    return zip(values, values.dropFirst()).map { abs($1 - $0) }.reduce(0, +) / Double(values.count - 1)
}

/// Follows a value that jumps between readings, without the lurches.
struct Glide {
    private(set) var value = 0.0
    private var settling = 0.0

    mutating func move(to target: Double, step: Double) {
        let gain = 1 - exp(-step / 0.25)
        settling += (target - settling) * gain
        value += (settling - value) * gain
    }
}

/// Averages throughput after the warm-up, with a smoothed value for live display.
struct ThroughputMeter {
    let duration: Double
    let warmup: Double
    private(set) var average = 0.0
    /// The live speed for display: `tick`'s estimate with the lurches between readings taken out.
    var shown: Double { glide.value }
    private var glide = Glide()
    /// The slowest and fastest half second or so since the warm-up.
    private(set) var range: SpeedRange?
    private var smoothed = 0.0
    private var lastElapsed = 0.0
    private var lastBytes: Int64 = 0
    private var warm: (elapsed: Double, bytes: Int64)?

    init(duration: Double, warmup: Double) {
        self.duration = duration
        self.warmup = warmup
    }

    mutating func tick(elapsed: Double, bytes: Int64) -> Double {
        let step = elapsed - lastElapsed
        let rate = estimate(elapsed: elapsed, bytes: bytes)
        if elapsed >= warmup {
            range = SpeedRange(lowest: min(range?.lowest ?? smoothed, smoothed), peak: max(range?.peak ?? smoothed, smoothed))
        }
        glide.move(to: rate, step: step)
        return rate
    }

    private mutating func estimate(elapsed: Double, bytes: Int64) -> Double {
        let step = elapsed - lastElapsed
        if step > 0.01 {
            let instant = Double(bytes - lastBytes) * 8 / 1e6 / step
            let keep = pow(0.75, step / 0.15)
            smoothed = smoothed == 0 ? instant : (1 - keep) * instant + keep * smoothed
            lastElapsed = elapsed
            lastBytes = bytes
        }
        if warm == nil && elapsed >= warmup { warm = (elapsed, bytes) }
        let settle = min(0.5, max(0.1, (duration - warmup) * 0.4))
        if let warm, elapsed - warm.elapsed >= settle {
            average = Double(bytes - warm.bytes) * 8 / 1e6 / (elapsed - warm.elapsed)
        } else if elapsed > 0 {
            average = Double(bytes) * 8 / 1e6 / elapsed
        }
        return elapsed < warmup ? smoothed : 0.2 * smoothed + 0.8 * average
    }
}

final class ByteCounter {
    private let lock = NSLock()
    private var total: Int64 = 0
    var value: Int64 { lock.withLock { total } }
    func add(_ count: Int64) { lock.withLock { total += count } }
}

private final class TimingDelegate: NSObject, URLSessionTaskDelegate {
    private let lock = NSLock()
    private var metrics: URLSessionTaskTransactionMetrics?

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        lock.withLock { self.metrics = metrics.transactionMetrics.last }
    }

    var reused: Bool { lock.withLock { metrics?.isReusedConnection ?? true } }
    var duration: Double? {
        lock.withLock {
            guard let start = metrics?.requestStartDate, let end = metrics?.responseEndDate else { return nil }
            return end.timeIntervalSince(start)
        }
    }
}

/// One connection that transfers data back to back until stopped. Each worker has its
/// own session, otherwise HTTP/2 would put every stream on a single connection.
final class StreamWorker: NSObject, URLSessionDataDelegate {
    static let uploadBody: Data = {
        // Incompressible, so nothing on the path can inflate the result.
        var generator = SystemRandomNumberGenerator()
        let block = Data((0..<8192).flatMap { _ in withUnsafeBytes(of: generator.next() as UInt64) { Array($0) } })
        var body = Data(capacity: 24_000_000)
        while body.count < 24_000_000 { body.append(block) }
        return body
    }()

    private let endpoint: TestEndpoint
    private let upload: Bool
    private let counter: ByteCounter
    private let queue: OperationQueue
    private var session: URLSession!
    private let lock = NSLock()
    private var stopped = false
    private var failureError: SpeedTestError?
    private var status = 0
    private var retryAfter: Double?
    private var rateRetries = 0
    private var errorRetries = 0

    var failure: SpeedTestError? { lock.withLock { failureError } }

    init(_ endpoint: TestEndpoint, upload: Bool, counter: ByteCounter) {
        self.endpoint = endpoint
        self.upload = upload
        self.counter = counter
        queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        super.init()
        session = URLSession(configuration: SpeedTest.sessionConfiguration, delegate: self, delegateQueue: queue)
    }

    func start(after delay: Double) {
        DispatchQueue.global().asyncAfter(deadline: .now() + delay) { [self] in
            // Held across creation so stop() cannot invalidate the session in between.
            lock.withLock {
                guard !stopped else { return }
                if upload {
                    var request = URLRequest(url: endpoint.upload)
                    request.httpMethod = "POST"
                    request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
                    session.uploadTask(with: request, from: Self.uploadBody.prefix(endpoint.uploadBytes)).resume()
                } else {
                    session.dataTask(with: endpoint.download).resume()
                }
            }
        }
    }

    func stop() {
        lock.withLock {
            stopped = true
            session.invalidateAndCancel()
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let http = response as? HTTPURLResponse
        status = http?.statusCode ?? 0
        retryAfter = http?.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        if !upload && status < 400 { counter.add(Int64(data.count)) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        counter.add(bytesSent)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let finishedStatus = status
        status = 0
        if let error {
            errorRetries += 1
            errorRetries <= 2 ? start(after: 0.05) : fail(SpeedTestError(message: error.localizedDescription))
        } else if finishedStatus == 429 || finishedStatus == 503 {
            rateRetries += 1
            rateRetries <= 2
                ? start(after: Double(rateRetries) * 0.4)
                : fail(rateLimitError(retryAfter))
        } else if finishedStatus >= 400 {
            fail(SpeedTestError(message: "The speed test server replied with HTTP \(finishedStatus)."))
        } else {
            rateRetries = 0
            errorRetries = 0
            start(after: 0)
        }
    }

    private func fail(_ error: SpeedTestError) { lock.withLock { failureError = error } }
}

func rateLimitError(_ retryAfter: Double?) -> SpeedTestError {
    SpeedTestError(message: rateLimitMessage(retryAfter: retryAfter), retryAfter: retryAfter ?? 300)
}

/// Cloudflare says how long a connection has to wait once it has used its allowance, often close to an hour.
func rateLimitMessage(retryAfter seconds: Double?) -> String {
    guard let seconds, seconds > 0 else { return "The speed test server is limiting requests. Try again later." }
    let minutes = Int((seconds / 60).rounded(.up))
    return "The speed test server is limiting requests. Try again in \(minutes) minute\(minutes == 1 ? "" : "s")."
}
