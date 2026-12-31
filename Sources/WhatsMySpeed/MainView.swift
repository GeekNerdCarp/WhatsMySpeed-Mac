import SwiftUI
import WhatsMySpeedCore

struct MainView: View {
    @ObservedObject var model: AppModel
    let open: (Tab) -> Void

    var body: some View {
        TabView(selection: Binding(get: { model.tab }, set: open)) {
            SpeedTestView(model: model)
                .tabItem { Label("Speed Test", systemImage: "gauge.with.needle") }.tag(Tab.test)
            HistoryView(model: model)
                .tabItem { Label("History", systemImage: "clock") }.tag(Tab.history)
            SettingsView(model: model)
                .tabItem { Label("Settings", systemImage: "gearshape") }.tag(Tab.settings)
            AboutView()
                .tabItem { Label("About", systemImage: "info.circle") }.tag(Tab.about)
        }
        .padding(16)
        .frame(width: 540, height: 560)
    }
}

// MARK: Speed test

private let downloadColor = Color(red: 0, green: 0.67, blue: 1)
private let uploadColor = Color(red: 0.1, green: 0.78, blue: 0.45)

func mbps(_ value: Double?) -> String {
    guard let value else { return "–" }
    return value.formatted(.number.precision(.fractionLength(value < 100 ? 1 : 0)))
}

struct SpeedTestView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)
            gauge
            HStack(spacing: 0) {
                result("Ping", model.progress?.pingMs.map { "\(Int($0.rounded()))" } ?? "–", "ms", .primary)
                result("Jitter", model.progress?.jitterMs.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "–", "ms", .primary)
                result("Download", mbps(model.progress?.downloadMbps), "Mbps", downloadColor)
                result("Upload", mbps(model.progress?.uploadMbps), "Mbps", uploadColor)
            }
            Group {
                if let error = model.testError {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                } else {
                    Text(status).foregroundStyle(.secondary)
                }
            }
            .font(.callout)
            .multilineTextAlignment(.center)
            .frame(minHeight: 34)
            Button(model.isTesting ? "Cancel" : model.progress == nil ? "Run Speed Test" : "Run Again") {
                model.isTesting ? model.cancelTest() : model.startTest()
            }
            .controlSize(.large)
            .keyboardShortcut(model.isTesting ? .cancelAction : .defaultAction)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    private var status: String {
        guard model.isTesting else {
            return model.progress.map { "Tested with \($0.server)" }
                ?? model.config.testService.note(model.testLength)
        }
        switch model.progress?.phase {
        case .download: return "Testing download…"
        case .upload: return "Testing upload…"
        default: return "Measuring latency…"
        }
    }

    private var current: (title: String, value: Double?) {
        guard let progress = model.progress else { return ("Download", nil) }
        return progress.phase == .upload ? ("Upload", progress.uploadMbps) : ("Download", progress.downloadMbps)
    }

    /// Square-root scale to 2.5 Gbps, so ordinary connections still move the dial visibly.
    private var fill: Double { min(1, ((current.value ?? 0) / 2500).squareRoot()) }

    private var gauge: some View {
        ZStack {
            arc(1).stroke(.quaternary, style: StrokeStyle(lineWidth: 16, lineCap: .round))
            if fill > 0 {
                arc(fill).stroke(
                    AngularGradient(colors: [downloadColor, uploadColor], center: .center,
                                    startAngle: .degrees(135), endAngle: .degrees(405)),
                    style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .animation(.easeOut(duration: 0.2), value: fill)
            }
            VStack(spacing: 2) {
                Text(current.title).font(.callout).foregroundStyle(.secondary)
                Text(mbps(current.value)).font(.system(size: 52, weight: .semibold)).monospacedDigit()
                Text("Mbps").foregroundStyle(.secondary)
            }
        }
        .frame(width: 220, height: 220)
        .accessibilityElement(children: .combine)
    }

    private func arc(_ amount: Double) -> some Shape {
        Circle().trim(from: 0, to: 0.75 * amount).rotation(.degrees(135))
    }

    private func result(_ title: String, _ value: String, _ unit: String, _ color: Color) -> some View {
        VStack(spacing: 3) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.semibold)).monospacedDigit().foregroundStyle(color)
            Text(unit).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: History

struct HistoryView: View {
    private enum Section: String, CaseIterable { case hours = "By Hour", days = "By Day", tests = "Speed Tests" }
    @ObservedObject var model: AppModel
    @State private var section = Section.hours
    @State private var confirmingClear = false

    var body: some View {
        VStack(spacing: 12) {
            Picker("View", selection: $section) {
                ForEach(Section.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch section {
            case .hours:
                usage(model.history.hours, format: .dateTime.month().day().hour().minute())
            case .days:
                usage(model.history.days, format: .dateTime.weekday().month().day())
            case .tests:
                tests
            }

            HStack {
                Toggle("Record usage", isOn: $model.config.historyEnabled)
                Spacer()
                Button("Clear History…") { confirmingClear = true }
                    .disabled(model.history == HistoryData())
            }
        }
        .padding(.top, 8)
        .confirmationDialog("Clear all usage and speed test history?", isPresented: $confirmingClear) {
            Button("Clear History", role: .destructive) { model.clearHistory() }
        } message: {
            Text("This can't be undone.")
        }
    }

    private func usage(_ entries: [UsageEntry], format: Date.FormatStyle) -> some View {
        Table(entries) {
            TableColumn(section == .hours ? "Hour" : "Day") { Text($0.start, format: format) }.width(130)
            TableColumn("Downloaded") { Text(formatBytes($0.downloadBytes).text).monospacedDigit() }.width(90)
            TableColumn("Uploaded") { Text(formatBytes($0.uploadBytes).text).monospacedDigit() }.width(90)
            TableColumn("Peak Download") { Text(model.format($0.peakDownloadBps).text).monospacedDigit() }.width(100)
        }
        .overlay { if entries.isEmpty { empty("No Usage Yet", "Usage appears here as your Mac uses the network.") } }
    }

    private var tests: some View {
        Table(model.history.tests) {
            TableColumn("Date") { Text($0.date, format: .dateTime.month().day().hour().minute()) }.width(115)
            TableColumn("Download") { speed($0.downloadMbps, $0.downloadRange) }.width(115)
            TableColumn("Upload") { speed($0.uploadMbps, $0.uploadRange) }.width(115)
            TableColumn("Ping") { Text("\(Int($0.pingMs.rounded())) ms").monospacedDigit() }.width(55)
        }
        .overlay { if model.history.tests.isEmpty { empty("No Speed Tests Yet", "Finished tests are saved here.") } }
    }

    private func speed(_ average: Double, _ range: SpeedRange?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(mbps(average) + " Mbps")
            if let range {
                Text("\(mbps(range.lowest)) to \(mbps(range.peak))").font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel("Lowest \(mbps(range.lowest)), peak \(mbps(range.peak))")
                    .help("Lowest and peak speed during the test")
            }
        }
        .monospacedDigit()
    }

    private func empty(_ title: String, _ detail: String) -> some View {
        ContentUnavailableView(title, systemImage: "clock", description: Text(detail))
    }
}

// MARK: Settings

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var confirmingClear = false
    @State private var checksForUpdates = UpdateService.shared.automaticallyChecks
    @State private var connections: [(id: String, name: String)] = [("", "All Connections")]

    var body: some View {
        Form {
            Section("Menu bar") {
                choice("Show", $model.config.displayMode)
                choice("Style", $model.config.meterStyle)
                Group {
                    choice("Layout", $model.config.layout)
                    choice("Labels", $model.config.labelStyle)
                    choice("Color", $model.config.widgetColor)
                }
                .disabled(model.config.meterStyle != .plain)
            }
            Section("Speeds") {
                choice("Unit", $model.config.speedUnit)
                Picker("Scale", selection: $model.config.speedScale) {
                    ForEach(SpeedScale.allCases, id: \.self) { Text($0.title(model.config.speedUnit)) }
                }
                choice("Decimals", $model.config.speedDecimals)
                Picker("Refresh", selection: $model.config.sampleRateSec) {
                    ForEach(Config.sampleRates, id: \.self) { Text(rateTitle($0)) }
                }
                Picker("Connection", selection: Binding(
                    get: { model.config.networkAdapter },
                    set: { id in model.selectAdapter(id, name: connections.first { $0.id == id }?.name ?? id) }
                )) {
                    ForEach(connections, id: \.id) { Text($0.name) }
                }
            }
            Section("App") {
                choice("Speed Test service", $model.config.testService)
                choice("Speed Test server", $model.config.testServer)
                choice("Speed Test length", $model.config.testLength)
                choice("Theme", $model.config.windowDesign)
                choice("Appearance", $model.config.theme)
                Toggle("Open at login", isOn: Binding(get: { model.opensAtLogin }, set: { model.setOpensAtLogin($0) }))
                if let error = model.loginError {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                Toggle("Check for updates automatically", isOn: $checksForUpdates)
                    .onChange(of: checksForUpdates) { UpdateService.shared.automaticallyChecks = checksForUpdates }
                LabeledContent("Usage and speed test history") {
                    Button("Clear History…") { confirmingClear = true }
                        .disabled(model.history == HistoryData())
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Clear all usage and speed test history?", isPresented: $confirmingClear) {
            Button("Clear History", role: .destructive) { model.clearHistory() }
        } message: {
            Text("This can't be undone.")
        }
        .onAppear {
            model.refreshLoginStatus()
            connections = connectionChoices(selected: model.config.networkAdapter,
                                            savedName: model.config.networkAdapterName)
        }
    }

    private func choice<T: Named>(_ title: String, _ selection: Binding<T>) -> some View {
        Picker(title, selection: selection) {
            ForEach(Array(T.allCases), id: \.self) { Text($0.title) }
        }
    }
}

// MARK: About

struct AboutView: View {
    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "development"

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text("WhatsMySpeed").font(.title.weight(.semibold))
            Text("Mac version \(version)").foregroundStyle(.secondary)
            Text("An unofficial Mac port of WhatsMySpeed for Windows by Shubham Bhamare, used under the MIT License.")
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
                .padding(.top, 8)
            Link("Original project on GitHub", destination: URL(string: "https://github.com/theshubh77/WhatsMySpeed")!)
            Text("Usage history stays on this Mac. The app contacts the speed test service when you run a test, and GitHub to check for updates. Only M-Lab publishes your results, and the app asks before using it.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
                .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
