import AppKit
import ServiceManagement
import WhatsMySpeedCore

enum Tab: Hashable { case test, history, settings, about }

@MainActor
final class AppModel: ObservableObject {
    @Published var config: Config { didSet { if config != oldValue { configChanged(from: oldValue) } } }
    @Published private(set) var speed = SpeedSample()
    /// The latest 40 readings, newest last.
    private(set) var recent: [SpeedSample] = []
    @Published private(set) var history: HistoryData
    @Published private(set) var progress: TestProgress?
    /// Speeds seen during the current or last test, as [fraction of the phase, Mbps].
    private(set) var downloadTrace: [[Double]] = []
    private(set) var uploadTrace: [[Double]] = []
    /// The running test keeps the length it started with.
    private var runningLength: TestLength?
    var testLength: TestLength { runningLength ?? config.testLength }
    @Published private(set) var testError: String?
    @Published private(set) var isTesting = false
    @Published private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
    @Published var loginError: String?
    @Published var tab = Tab.test

    /// Called whenever the menu bar meter needs redrawing.
    var onChange: () -> Void = {}
    var onDesignChange: () -> Void = {}
    let isFirstLaunch: Bool

    private let configURL: URL
    private let store: HistoryStore
    private let monitor = NetworkMonitor()
    private var timer: Timer?
    private var testTask: Task<Void, Never>?

    init() {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("WhatsMySpeed")
        configURL = folder.appendingPathComponent("config.json")
        isFirstLaunch = !FileManager.default.fileExists(atPath: configURL.path)
        config = Config.load(from: configURL)
        store = HistoryStore(url: folder.appendingPathComponent("history.json"))
        history = store.data
        monitor.target = config.networkAdapter
        if isFirstLaunch { saveConfig() }
    }

    func start() {
        tick()
        restartTimer()
    }

    private func restartTimer() {
        timer?.invalidate()
        let timer = Timer(timeInterval: Double(config.sampleRateSec), repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.1
        // .common keeps the meter moving while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        speed = monitor.sample()
        recent = (recent + [speed]).suffix(40)
        if config.historyEnabled {
            store.record(speed)
            store.flushIfDue()
            history = store.data
        }
        onChange()
    }

    private func configChanged(from old: Config) {
        saveConfig()
        if config.networkAdapter != old.networkAdapter {
            monitor.target = config.networkAdapter
            speed = monitor.sample()
        }
        if config.sampleRateSec != old.sampleRateSec { restartTimer() }
        if config.windowDesign != old.windowDesign { onDesignChange() }
        onChange()
    }

    private func saveConfig() {
        do { try config.save(to: configURL) } catch {
            NSLog("WhatsMySpeed: could not save settings: \(error.localizedDescription)")
        }
    }

    func format(_ bytesPerSec: Double) -> FormattedSpeed {
        formatSpeed(bytesPerSec, unit: config.speedUnit, scale: config.speedScale, decimals: config.speedDecimals)
    }

    // MARK: Speed test

    func startTest() {
        guard !isTesting, config.testService != .mlab || config.mlabAllowed || askToUseMLab() else { return }
        isTesting = true
        let length = config.testLength
        runningLength = length
        testError = nil
        downloadTrace = []
        uploadTrace = []
        let services = config.testService.candidates(mlabAllowed: config.mlabAllowed)
        let server = config.testServer
        progress = TestProgress()
        progress?.phaseSeconds = services[0].phaseSeconds(length)
        testTask = Task {
            do {
                let result = try await SpeedTest.run(services, server: server, length: length) { update in
                    Task { @MainActor in if self.isTesting { self.record(update) } }
                }
                progress = result
                store.record(TestRun(date: Date(), pingMs: result.pingMs ?? 0, jitterMs: result.jitterMs ?? 0,
                                     downloadMbps: result.downloadMbps ?? 0, uploadMbps: result.uploadMbps ?? 0,
                                     server: result.server, downloadRange: result.downloadRange,
                                     uploadRange: result.uploadRange))
                history = store.data
            } catch {
                progress = nil
                if !Task.isCancelled { testError = error.localizedDescription }
            }
            runningLength = nil
            isTesting = false
        }
    }

    /// About 160 points draw a smooth line, however long the test.
    private static func add(_ mbps: Double?, at fraction: Double, to trace: inout [[Double]]) {
        guard let mbps, fraction >= 1 || fraction - (trace.last?[0] ?? -1) >= 1.0 / 161 else { return }
        trace.append([fraction, mbps])
    }

    private func askToUseMLab() -> Bool {
        let alert = NSAlert()
        alert.messageText = "Test with M-Lab?"
        alert.informativeText = "M-Lab is a nonprofit that studies the Internet. It publishes every result, with your "
            + "public IP address and the time of the test, for anyone to see. Results can't be removed later."
        alert.addButton(withTitle: "Test with M-Lab")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return false }
        config.mlabAllowed = true
        return true
    }

    private func record(_ update: TestProgress) {
        // A service that fails partway hands over to the next one, which starts again.
        if update.phase == .ping && !(downloadTrace.isEmpty && uploadTrace.isEmpty) {
            downloadTrace = []
            uploadTrace = []
        }
        if update.phase == .download { Self.add(update.downloadMbps, at: update.fraction, to: &downloadTrace) }
        if update.phase == .upload { Self.add(update.uploadMbps, at: update.fraction, to: &uploadTrace) }
        progress = update
    }

    func cancelTest() { testTask?.cancel() }

    // MARK: History and login item

    func clearHistory() {
        store.clear()
        history = store.data
    }

    func flush() { store.flush() }

    func setOpensAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = SMAppService.mainApp.status == .requiresApproval
                ? "Allow WhatsMySpeed in System Settings > General > Login Items." : nil
        } catch {
            loginError = error.localizedDescription
        }
        refreshLoginStatus()
    }

    func refreshLoginStatus() { opensAtLogin = SMAppService.mainApp.status == .enabled }
}
