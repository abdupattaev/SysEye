import SwiftUI
import ServiceManagement

enum DashboardMode { case closed, hover, clicked }
enum StatusAction: Equatable { case openDashboard, closeDashboard, openWindow }

func statusAction(clicks: Int, mode: DashboardMode) -> StatusAction {
    if clicks >= 2 { return .openWindow }
    return mode == .clicked ? .closeDashboard : .openDashboard
}

// Import only UI settings from the predecessor. Login is registered by the new bundle.
func migratePreferences() {
    let defaults = UserDefaults.standard
    guard !defaults.bool(forKey:"importedAppearance") else { return }
    let legacy = defaults.persistentDomain(forName:"app.lightsys.monitor") ?? [:]
    for key in ["look","menu","palette","texture","style","horizon","topCount","focus","split","dashboard","expanded"] {
        if defaults.object(forKey:key) == nil, let value = legacy[key] { defaults.set(value,forKey:key) }
    }
    defaults.set(true,forKey:"importedAppearance")
}

enum Page: String, CaseIterable {
    case performance = "Performance", processes = "Processes", cleanup = "Cleanup", settings = "Settings"
    var symbol: String {
        switch self {
        case .processes: "list.bullet.rectangle"
        case .performance: "chart.xyaxis.line"
        case .cleanup: "sparkles"
        case .settings: "gearshape"
        }
    }
}

enum Palette: String, CaseIterable {
    case tide = "Ocean", lavender = "Iris", pine = "Pine", ember = "Ember", slate = "Graphite"
    var colors: [Color] {
        switch self {
        case .tide: [.blue, .teal, .indigo, .cyan, .mint, .purple]
        case .lavender: [.purple, .indigo, .pink, .blue, .teal, .cyan]
        case .pine: [.teal, .green, .mint, .indigo, .blue, .cyan]
        case .ember: [.orange, .pink, .red, .purple, .indigo, .brown]
        case .slate: Array(repeating: Color.primary.opacity(0.72), count: 6)
        }
    }
}
enum ChartStyle: String, CaseIterable {
    case area = "Area", line = "Line", bars = "Bars"
}
enum Texture: String, CaseIterable {
    case dots = "Dots", grid = "Grid", plain = "Plain"
}
enum Look: String, CaseIterable {
    case system = "System", light = "Light", dark = "Dark"
    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

extension Metric {
    var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .gpu: "square.3.layers.3d"
        case .memory: "memorychip"
        case .disk: "internaldrive"
        case .network: "arrow.up.arrow.down"
        case .swap: "arrow.left.arrow.right"
        }
    }
    var short: String { self == .memory ? "RAM" : rawValue }
    func label(_ v: Double?) -> String { isRate ? rate(v) : percent(v) }
}
func percent(_ v: Double?, detail: Bool = false) -> String {
    guard let v else { return "—" }
    return String(format: detail ? "%.1f%%" : "%.0f%%", v)
}
func bytes(_ v: Double?) -> String {
    guard var n = v else { return "—" }
    let units = ["B", "KB", "MB", "GB", "TB"]
    var i = 0
    while n >= 1024 && i < units.count-1 { i += 1; n /= 1024 }
    return String(format: n >= 100 || i == 0 ? "%.0f %@" : "%.1f %@", n, units[i])
}
func rate(_ v: Double?) -> String { v == nil ? "—" : bytes(v) + "/s" }

final class Monitor: ObservableObject {
    let hardware = Hardware()
    @Published var page = Page.performance {
        didSet {
            guard oldValue != page else { return }
            syncProcesses()
            if visible && page == .performance { present() }
        }
    }
    @Published var style = ChartStyle(rawValue: UserDefaults.standard.string(forKey:"style") ?? "") ?? .area {
        didSet { save(style.rawValue, "style") }
    }
    @Published var texture = Texture(rawValue: UserDefaults.standard.string(forKey:"texture") ?? "") ?? .dots {
        didSet { save(texture.rawValue, "texture") }
    }
    @Published var hoverEnabled = UserDefaults.standard.bool(forKey:"hoverEnabled") {
        didSet { save(hoverEnabled,"hoverEnabled") }
    }
    @Published var focus = UserDefaults.standard.object(forKey:"focus") as? Bool ?? true {
        didSet { save(focus, "focus"); resizePreview?() }
    }
    @Published var horizon = [30,60,120].first { $0 == UserDefaults.standard.integer(forKey:"horizon") } ?? 60 {
        didSet { save(horizon, "horizon") }
    }
    @Published var selected = Metric.cpu
    @Published var split = UserDefaults.standard.bool(forKey: "split") { didSet { save(split,"split") } }
    @Published var palette = Palette(rawValue: UserDefaults.standard.string(forKey: "palette") ?? "") ?? .tide {
        didSet { save(palette.rawValue,"palette") }
    }
    @Published var look = Look(rawValue: UserDefaults.standard.string(forKey: "look") ?? "") ?? .system {
        didSet { save(look.rawValue,"look"); NSApp.appearance = look.appearance }
    }
    @Published var menu = UserDefaults.standard.stringArray(forKey: "menu") ?? ["CPU","Memory","GPU"] {
        didSet { save(menu,"menu"); refreshMenu?() }
    }
    @Published var dashboard = UserDefaults.standard.stringArray(forKey: "dashboard") ?? Metric.allCases.map(\.rawValue) {
        didSet { save(dashboard,"dashboard"); resizePreview?() }
    }
    @Published var topCount = UserDefaults.standard.integer(forKey: "topCount") == 2 ? 2 : 1 {
        didSet { save(topCount,"topCount"); resizePreview?() }
    }
    @Published var expanded = UserDefaults.standard.bool(forKey: "expanded") { didSet { save(expanded,"expanded"); resizePreview?() } }
    @Published var login = false
    @Published var loginMessage: String?
    @Published var history = [Sample]()
    @Published private(set) var rows = [ProcessRow]()
    private(set) var topApps = [ProcessRow]()
    private var clocks = [Int32:UInt64]()
    private var clockStamp: TimeInterval = 0
    private var processTimer: DispatchSourceTimer?
    private var generation = 0
    var latest: Sample { history.last ?? Sample() }
    var background = [Sample]()
    var visible = false {
        didSet {
            guard visible != oldValue else { return }
            syncProcesses()
            if visible { present() }
        }
    }
    var showingPreview = false {
        didSet {
            if showingPreview { sampleApps(); present() }
            else { topApps = []; clocks = [:] }
        }
    }
    var open: ((Page) -> Void)?
    var refreshMenu: (() -> Void)?
    var preview: (() -> Void)?
    var resizePreview: (() -> Void)?
    private let queue = DispatchQueue(label: "app.syseye.sampling", qos: .utility)
    private let sampler = Sampler()
    private var timer: DispatchSourceTimer?

    func color(_ m: Metric) -> Color { palette.colors[Metric.allCases.firstIndex(of: m)!] }
    private func save(_ value: Any, _ key: String) { UserDefaults.standard.set(value, forKey: key) }
    func show(_ metric: Metric) {
        selected = metric
        open?(.performance)
    }
    func start() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .milliseconds(240), repeating: .seconds(1), leeway: .milliseconds(90))
        let tick = { [weak self] in
            guard let self else { return }
            let sample = self.sampler.collect()
            DispatchQueue.main.async {
                if sample.date.timeIntervalSince(self.background.last?.date ?? sample.date) > 5 { self.background.removeAll() }
                self.background.append(sample)
                if self.background.count > 120 { self.background.removeFirst() }
                self.refreshMenu?()
                if self.showingPreview { self.sampleApps() }
                if self.showingPreview || (self.visible && (self.page == .processes || self.page == .performance)) {
                    self.present()
                }
            }
        }
        queue.async { tick() }
        timer.setEventHandler(handler:tick)
        self.timer = timer
        timer.resume()
    }
    private func present() {
        history = background
    }

    private func syncProcesses() {
        let needed = visible && page == .processes
        guard needed != (processTimer != nil) else { return }
        generation += 1
        guard needed else {
            processTimer?.cancel()
            processTimer = nil
            rows.removeAll()
            return
        }
        let token = generation
        let timer = DispatchSource.makeTimerSource(queue: queue)
        let processes = ProcessSampler()
        let read = { [weak self] in
            let data = processes.collect()
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                self.rows = data
            }
        }
        // Populate names immediately, then get a short first interval for rates.
        queue.async { read() }
        timer.schedule(deadline:.now() + .milliseconds(260),repeating:.seconds(1),leeway:.milliseconds(75))
        timer.setEventHandler(handler:read)
        processTimer = timer
        timer.resume()
    }

    func sampleApps() {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - clockStamp
        guard elapsed >= 0.16 || clocks.isEmpty else { return }
        var next = [Int32:UInt64]()
        var apps = [ProcessRow]()
        let divisor = 1e7 * max(elapsed,0.001) * Double(max(1,ProcessInfo.processInfo.processorCount))
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            let pid = app.processIdentifier
            let time = lsAppCPU(pid)
            guard time > 0 else { continue }
            next[pid] = time
            guard let start = clocks[pid], time >= start else { continue }
            apps.append(ProcessRow(id:.init(pid:pid,birth:0), name:app.localizedName ?? "App",
                cpu:min(100,Double(time-start)/divisor), gpu:nil, memory:nil,disk:nil,threads:0))
        }
        clockStamp = now
        clocks = next
        topApps = Array(apps.sorted { ($0.cpu ?? 0) > ($1.cpu ?? 0) }.prefix(2))
    }
    func checkLogin() {
        login = SMAppService.mainApp.status == .enabled
        if login { loginMessage = nil }
        if SMAppService.mainApp.status == .requiresApproval {
            loginMessage = "Allow SysEye in System Settings → General → Login Items."
        }
    }
    func setLogin(_ enabled: Bool) {
        loginMessage = nil
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch { loginMessage = error.localizedDescription }
        checkLogin()
    }
}
typealias LocalState<Value> = SwiftUI.State<Value>

// A shared timestamp keeps the six cards aligned while the live buffer advances.
func dashboardDate(in history:[Sample],slot:Int) -> Date? {
    let series = history.suffix(30)
    let capacity = max(8,series.count)
    guard (0..<capacity).contains(slot), !series.isEmpty else { return nil }
    return series[max(series.startIndex,series.endIndex-capacity+slot)].date
}
