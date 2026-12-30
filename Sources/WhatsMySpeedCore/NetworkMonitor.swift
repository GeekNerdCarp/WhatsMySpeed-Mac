import CNetCounters
import Foundation
import SystemConfiguration

public struct Counters {
    public var received: UInt64
    public var sent: UInt64
    public init(received: UInt64, sent: UInt64) {
        self.received = received
        self.sent = sent
    }
}

public struct SpeedSample {
    public var downloadBps = 0.0
    public var uploadBps = 0.0
    public var downloadBytes: UInt64 = 0
    public var uploadBytes: UInt64 = 0
    public init(downloadBps: Double = 0, uploadBps: Double = 0, downloadBytes: UInt64 = 0, uploadBytes: UInt64 = 0) {
        self.downloadBps = downloadBps
        self.uploadBps = uploadBps
        self.downloadBytes = downloadBytes
        self.uploadBytes = uploadBytes
    }
}

/// Turns successive counter readings into rates.
public final class NetworkMonitor {
    private let read: (String) -> [String: Counters]
    private let now: () -> TimeInterval
    private var last: [String: Counters]?
    private var lastTime: TimeInterval = 0
    /// Interface to track; empty means every physical connection.
    public var target = "" {
        didSet { if target != oldValue { last = nil } }
    }

    private static let maxBytesPerSec = 12_500_000_000.0 // 100 Gbps

    public init(read: @escaping (String) -> [String: Counters] = readCounters,
                now: @escaping () -> TimeInterval = { Date().timeIntervalSinceReferenceDate }) {
        self.read = read
        self.now = now
    }

    public func sample() -> SpeedSample {
        let current = read(target)
        let time = now()
        let elapsed = time - lastTime
        let previous = last
        last = current
        lastTime = time
        // A first reading, a clock change or a wake from sleep only sets a new baseline.
        guard let previous, elapsed > 0, elapsed <= 10 else { return SpeedSample() }

        let limit = UInt64(Self.maxBytesPerSec * elapsed)
        // A counter that went backwards was reset, so it contributes nothing.
        func delta(_ new: UInt64, _ old: UInt64) -> UInt64 {
            new >= old && new - old <= limit ? new - old : 0
        }
        var result = SpeedSample()
        for (name, counters) in current {
            guard let old = previous[name] else { continue }
            result.downloadBytes += delta(counters.received, old.received)
            result.uploadBytes += delta(counters.sent, old.sent)
        }
        result.downloadBps = Double(result.downloadBytes) / elapsed
        result.uploadBps = Double(result.uploadBytes) / elapsed
        return result
    }
}

public struct Adapter: Identifiable, Hashable {
    public var id: String
    public var name: String
    public var isVPN: Bool
}

/// VPN tunnels are left out of automatic mode because their traffic is already
/// counted on the physical interface that carries it.
private func isPhysical(_ name: String) -> Bool {
    name.hasPrefix("en") || name.hasPrefix("pdp_ip")
}

private func isTunnel(_ name: String) -> Bool {
    ["utun", "ipsec", "ppp", "tun", "tap"].contains { name.hasPrefix($0) }
}

/// Names of running interfaces, and whether each has a routable address.
private func runningInterfaces() -> [String: Bool] {
    var head: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&head) == 0 else { return [:] }
    defer { freeifaddrs(head) }
    var result: [String: Bool] = [:]
    var next = head
    while let entry = next?.pointee {
        next = entry.ifa_next
        guard entry.ifa_flags & UInt32(IFF_UP) != 0, entry.ifa_flags & UInt32(IFF_RUNNING) != 0 else { continue }
        let name = String(cString: entry.ifa_name)
        let hasIPv4 = entry.ifa_addr?.pointee.sa_family == UInt8(AF_INET)
        result[name] = (result[name] ?? false) || hasIPv4
    }
    return result
}

public func readCounters(target: String) -> [String: Counters] {
    let names = target.isEmpty ? runningInterfaces().keys.filter(isPhysical) : [target]
    var result: [String: Counters] = [:]
    for name in names {
        var received: UInt64 = 0, sent: UInt64 = 0
        if wms_read_counters(name, &received, &sent) {
            result[name] = Counters(received: received, sent: sent)
        }
    }
    return result
}

/// Connections that have an address right now, physical ones first.
public func listAdapters() -> [Adapter] {
    var labels: [String: String] = [:]
    for interface in SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? [] {
        if let bsd = SCNetworkInterfaceGetBSDName(interface) as String?,
           let label = SCNetworkInterfaceGetLocalizedDisplayName(interface) as String? {
            labels[bsd] = label
        }
    }
    return runningInterfaces()
        .filter { $0.value && (isPhysical($0.key) || isTunnel($0.key)) }
        .map { name, _ in
            Adapter(id: name, name: labels[name] ?? (isTunnel(name) ? "VPN" : name), isVPN: isTunnel(name))
        }
        .sorted { ($0.isVPN ? 1 : 0, $0.name, $0.id) < ($1.isVPN ? 1 : 0, $1.name, $1.id) }
}
