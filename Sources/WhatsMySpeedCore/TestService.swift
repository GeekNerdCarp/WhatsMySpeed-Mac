import Foundation

/// Who measures the speed. Automatic uses the first one that is able to.
public enum TestService: String, Codable, CaseIterable {
    case automatic, cloudflare, apple, librespeed, mlab

    /// The services to try, in order. M-Lab publishes the user's IP address, so it is only used with their consent. It
    /// comes last because it measures a single connection, which reads low on fast lines.
    public func candidates(mlabAllowed: Bool) -> [TestService] {
        guard self == .automatic else { return [self] }
        return mlabAllowed ? [.cloudflare, .apple, .librespeed, .mlab] : [.cloudflare, .apple, .librespeed]
    }

    /// M-Lab's tests always last 10 seconds. LibreSpeed's servers are run by volunteers, so 15 is the most asked of them.
    public func phaseSeconds(_ length: TestLength) -> Double {
        switch self {
        case .mlab: return 10
        case .librespeed: return min(15, length.phaseSeconds)
        case .automatic, .cloudflare, .apple: return length.phaseSeconds
        }
    }

    /// Shown before a test.
    public func note(_ length: TestLength) -> String {
        switch self {
        case .mlab: return "Takes about 25 seconds and can use 2 GB or more on a fast connection."
        case .librespeed where length == .extended: return TestLength.standard.note
        default: return length.note
        }
    }
}

extension SpeedTest {
    private static let blockLock = NSLock()
    nonisolated(unsafe) private static var cloudflareBlockedUntil = Date.distantPast

    /// Runs the test with the first service that works, starting over with the next when one fails.
    public static func run(_ services: [TestService], server: TestServer = .automatic, length: TestLength,
                           onProgress: @escaping (TestProgress) -> Void) async throws -> TestProgress {
        let blocked = blockLock.withLock { cloudflareBlockedUntil > Date() }
        let usable = services.count > 1 && blocked ? services.filter { $0 != .cloudflare } : services
        return try await firstWorking(usable) { service in
            do {
                return try await SpeedTest(service: service, server: server, phaseSeconds: service.phaseSeconds(length))
                    .run(onProgress: onProgress)
            } catch let error as SpeedTestError where service == .cloudflare && error.retryAfter != nil {
                blockLock.withLock { cloudflareBlockedUntil = Date().addingTimeInterval(error.retryAfter!) }
                throw error
            }
        }
    }

    /// If every service fails, the first one's error is the one worth showing.
    static func firstWorking<T>(_ services: [TestService], _ attempt: (TestService) async throws -> T) async throws -> T {
        var firstError: Error?
        for service in services {
            do { return try await attempt(service) } catch {
                try Task.checkCancellation()
                if (error as? URLError)?.code == .notConnectedToInternet { throw error }
                firstError = firstError ?? error
            }
        }
        throw firstError ?? SpeedTestError(message: "No speed test service is available.")
    }
}

// MARK: LibreSpeed

struct LibreSpeedServer: Decodable {
    let name, server, dlURL, ulURL, pingURL: String

    /// "Detroit, Michigan (RackGenius)" becomes "Detroit, Michigan".
    var place: String { name.components(separatedBy: " (").first ?? name }
    private var base: String { (server.hasPrefix("//") ? "https:" + server : server) + (server.hasSuffix("/") ? "" : "/") }
    var endpoint: TestEndpoint? {
        guard base.hasPrefix("https://"), let ping = URL(string: base + pingURL),
              let download = URL(string: base + dlURL + "?ckSize=100"), let upload = URL(string: base + ulURL) else { return nil }
        return TestEndpoint(name: "LibreSpeed (\(place))", ping: ping, download: download, upload: upload)
    }
}

enum LibreSpeed {
    /// The public servers that answer, fastest reply first. A chosen city can have more than one.
    static func nearest(_ server: TestServer = .automatic) async throws -> [TestEndpoint] {
        let session = URLSession(configuration: SpeedTest.sessionConfiguration)
        defer { session.invalidateAndCancel() }
        let (data, _) = try await session.data(from: URL(string: "https://librespeed.org/backend-servers/servers.php")!)
        let endpoints = try JSONDecoder().decode([LibreSpeedServer].self, from: data)
            .filter { server == .automatic || $0.place.hasPrefix(server.city + ",") }.compactMap(\.endpoint)
        let timed = await withTaskGroup(of: (TestEndpoint, Double)?.self) { group in
            for endpoint in endpoints {
                group.addTask {
                    var request = URLRequest(url: endpoint.ping)
                    request.timeoutInterval = 2
                    // The first request also pays for connecting, so the second one is timed.
                    guard let first = try? await session.data(for: request),
                          (first.1 as? HTTPURLResponse)?.statusCode == 200 else { return nil }
                    let start = Date()
                    guard (try? await session.data(for: request)) != nil else { return nil }
                    return (endpoint, Date().timeIntervalSince(start))
                }
            }
            return await group.reduce(into: [(TestEndpoint, Double)]()) { if let answer = $1 { $0.append(answer) } }
        }
        return timed.sorted { $0.1 < $1.1 }.map(\.0)
    }
}

// MARK: Apple

/// Runs the network test that is built into macOS. Its live line drives the display and its results file gives the result.
final class AppleTest {
    struct Result: Decodable {
        let dl_throughput, ul_throughput: Double
    }
    private let process = Process()
    private let results = FileManager.default.temporaryDirectory.appendingPathComponent("whatsmyspeed-\(UUID().uuidString).json")
    private let lock = NSLock()
    private var text = ""
    private var terminal: FileHandle?

    func start(phaseSeconds: Double) throws {
        // It only reports live speeds to a terminal.
        var ours: Int32 = 0, theirs: Int32 = 0
        guard openpty(&ours, &theirs, nil, nil, nil) == 0 else {
            throw SpeedTestError(message: "Apple's network test could not start.")
        }
        let handle = FileHandle(fileDescriptor: ours, closeOnDealloc: true)
        let output = FileHandle(fileDescriptor: theirs, closeOnDealloc: true)
        handle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { handle.readabilityHandler = nil; return }
            self?.lock.withLock { self!.text = String((self!.text + String(decoding: data, as: UTF8.self)).suffix(400)) }
        }
        terminal = handle
        process.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
        process.arguments = ["-s", "-M", "\(Int(phaseSeconds * 2))", "-c" + results.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = output
        try process.run()
        try? output.close()
    }

    var isRunning: Bool { process.isRunning }
    var live: (download: Double, upload: Double)? { Self.parse(lock.withLock { text }) }

    func finish() throws -> Result {
        guard let data = try? Data(contentsOf: results), let result = try? JSONDecoder().decode(Result.self, from: data),
              result.dl_throughput > 0, result.ul_throughput > 0 else {
            throw SpeedTestError(message: "Apple's network test did not finish.")
        }
        return result
    }

    func stop() {
        if process.isRunning { process.terminate() }
        terminal?.readabilityHandler = nil
        try? FileManager.default.removeItem(at: results)
    }

    /// The latest "Downlink: 999.658 Mbps, 1092 RPM - Uplink: 0.000 Mbps, 0 RPM", in Mbps.
    static func parse(_ text: String) -> (download: Double, upload: Double)? {
        let pattern = #/Downlink: ([\d.]+) ([KMG]?)bps.*?Uplink: ([\d.]+) ([KMG]?)bps/#
        guard let match = text.matches(of: pattern).last,
              let down = Double(match.1), let up = Double(match.3) else { return nil }
        let scale: [Substring: Double] = ["": 1e-6, "K": 1e-3, "M": 1, "G": 1e3]
        return (down * scale[match.2]!, up * scale[match.4]!)
    }
}

// MARK: M-Lab

/// One direction of M-Lab's ndt7 test: a single WebSocket that is kept as busy as possible.
/// https://github.com/m-lab/ndt-server/blob/main/spec/ndt7-protocol.md
final class NDTStream: NSObject, URLSessionWebSocketDelegate {
    struct Server: Decodable {
        let machine: String
        struct Place: Decodable { let city: String? }
        let location: Place?
        let urls: [String: String]
    }
    private struct Nearest: Decodable { let results: [Server]? }
    private struct Measurement: Decodable {
        struct TCP: Decodable { let MinRTT, RTTVar: Double? }
        let TCPInfo: TCP?
    }

    let counter = ByteCounter()
    private let upload: Bool
    private let lock = NSLock()
    private var session: URLSession!
    private var task: URLSessionWebSocketTask!
    private var opened = false, closed = false
    private var sent = 0, size = 1 << 13
    private var roundTrip: (ping: Double, jitter: Double)?
    private static let load = StreamWorker.uploadBody.prefix(1 << 20)

    var isOpen: Bool { lock.withLock { opened } }
    var isClosed: Bool { lock.withLock { closed } }
    /// In milliseconds, as the server's end of the connection sees it.
    var latency: (ping: Double, jitter: Double)? { lock.withLock { roundTrip } }

    static func nearest(_ server: TestServer = .automatic) async throws -> [Server] {
        let session = URLSession(configuration: SpeedTest.sessionConfiguration)
        defer { session.invalidateAndCancel() }
        let site = server.mlabSite
        let near = site.map { "&lat=\($0.latitude)&lon=\($0.longitude)" } ?? ""
        let url = URL(string: "https://locate.measurementlab.net/v2/nearest/ndt/ndt7?client_name=whatsmyspeed-macos" + near)!
        let (data, response) = try await session.data(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 204 || status == 429 {
            throw SpeedTestError(message: "M-Lab allows 40 tests a day. Try again tomorrow, or choose another service.")
        }
        guard let servers = try? JSONDecoder().decode(Nearest.self, from: data).results, !servers.isEmpty else {
            throw SpeedTestError(message: "M-Lab has no test server available right now.")
        }
        guard let site else { return servers }
        // It answers with the nearest few, which can be in other cities.
        let chosen = servers.filter { $0.machine.contains("-\(site.code)") }
        if chosen.isEmpty { throw server.unavailable }
        return chosen
    }

    init(url: URL, upload: Bool) {
        self.upload = upload
        super.init()
        session = URLSession(configuration: SpeedTest.sessionConfiguration, delegate: self, delegateQueue: nil)
        task = session.webSocketTask(with: url, protocols: ["net.measurementlab.ndt.v7"])
        task.maximumMessageSize = 1 << 24
        task.resume()
        receive()
    }

    func stop() { session.invalidateAndCancel() }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        lock.withLock { opened = true }
        if upload { for _ in 0..<2 { send() } }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.withLock { closed = true }
    }

    private func receive() {
        task.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(.data(let data)): counter.add(Int64(data.count))
            case .success(.string(let text)): note(text)
            case .success: break
            case .failure: lock.withLock { self.closed = true }; return
            }
            receive()
        }
    }

    private func note(_ text: String) {
        guard let tcp = try? JSONDecoder().decode(Measurement.self, from: Data(text.utf8)).TCPInfo,
              let ping = tcp.MinRTT, ping > 0 else { return }
        lock.withLock { roundTrip = (ping / 1000, (tcp.RTTVar ?? 0) / 1000) }
    }

    /// Messages start small and grow with the speed, so slow connections are not swamped.
    private func send() {
        let count = lock.withLock { () -> Int in
            if size < Self.load.count && size < sent / 16 { size *= 2 }
            return size
        }
        task.send(.data(Self.load.prefix(count))) { [weak self] error in
            guard let self else { return }
            if error != nil { lock.withLock { self.closed = true }; return }
            lock.withLock { self.sent += count }
            counter.add(Int64(count))
            send()
        }
    }
}
