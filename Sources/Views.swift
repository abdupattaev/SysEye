import SwiftUI
import ServiceManagement

struct Background: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = material
        view.state = .active
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct Live: View {
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(.green).frame(width:7,height:7)
            Text("Live").font(.callout.weight(.medium)).foregroundStyle(.secondary)
        }
    }
}

struct Manager: View {
    @ObservedObject var model: Monitor
    @ObservedObject var cleaner: Cleaner
    @LocalState private var search = ""
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:5) {
                HStack(spacing:7) {
                    Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:36,height:36)
                    Text("SysEye").font(.system(size:19,weight:.bold,design:.rounded))
                }.padding(.leading,5).padding(.bottom,24)
                ForEach(Page.allCases, id:\.self) { page in
                    if page == .cleanup { Spacer() }
                    Button {
                        withAnimation(reduce ? nil : .easeOut(duration:0.16)) { model.page = page }
                    } label: {
                        HStack(spacing:10) {
                            Image(systemName:page.symbol).frame(width:20).foregroundStyle(model.color(.cpu))
                            Text(page.rawValue).fontWeight(model.page == page ? .semibold : .regular)
                            Spacer()
                        }.padding(.horizontal,12).frame(height:37).contentShape(Rectangle())
                        .background {
                            if model.page == page {
                                Capsule().fill(model.color(.cpu).opacity(0.08)).glassEffect(.regular)
                            }
                        }
                    }.buttonStyle(.plain)
                    if page == .processes && model.page == .processes {
                        ProcessResources(model:model)
                    }
                }
                Divider().padding(.vertical,10)
                VStack(alignment:.leading,spacing:4) {
                    Text(model.hardware.chip).fontWeight(.medium)
                    Text("\(ProcessInfo.processInfo.processorCount) cores  ·  \(ProcessInfo.processInfo.physicalMemory / 1073741824) GB RAM")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(.leading,12)
            }.padding(.horizontal,12).padding(.top,49).padding(.bottom,24)
                .frame(width:184).background(Aurora(accent:model.color(.cpu)).opacity(0.56))
                .background(Background(material:.sidebar))
            Divider()
            VStack(alignment:.leading,spacing:18) {
                HStack(spacing:14) {
                    Text(model.page.rawValue).font(.system(size:26,weight:.bold,design:.rounded))
                    if model.page == .processes || model.page == .performance { Live() }
                    Spacer()
                    if model.page == .performance {
                        Picker("History", selection:$model.horizon) {
                            Text("30s").tag(30)
                            Text("1m").tag(60)
                            Text("2m").tag(120)
                        }.labelsHidden().pickerStyle(.segmented).frame(width:136).help("Graph history")
                        Menu {
                            Picker("Chart style", selection:$model.style) {
                                ForEach(ChartStyle.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                            }.pickerStyle(.inline)
                            Divider()
                            Picker("Background", selection:$model.texture) {
                                ForEach(Texture.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                            }.pickerStyle(.inline)
                        } label: {
                            Image(systemName:"slider.horizontal.3").frame(width:30,height:30)
                        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Chart style and background")
                    }
                    if model.page == .processes {
                        HStack {
                            Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                            TextField("Search name or PID",text:$search).textFieldStyle(.plain)
                            if !search.isEmpty {
                                Button { search = "" } label: { Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain)
                            }
                        }.padding(.horizontal,12).frame(width:215,height:32).background(.quaternary.opacity(0.55),in:Capsule())
                    }
                }.frame(height:36)
                if model.page == .performance { Overview(model:model) }
                switch model.page {
                case .processes: Processes(model:model, search:$search)
                case .performance: Performance(model:model)
                case .settings: Preferences(model:model)
                case .cleanup: CleanupView(cleaner:cleaner)
                }
            }.padding(.horizontal,24).padding(.top,25).padding(.bottom,20)
                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                .background(Aurora(accent:model.color(.cpu)).opacity(model.page == .cleanup ? 0.15 : 0.28))
                .background(Color(nsColor:.windowBackgroundColor).opacity(0.89))
        }.background(Background(material:.underWindowBackground))
            .ignoresSafeArea().frame(minWidth:1000,minHeight:620)
    }
}

struct Preferences: View {
    @ObservedObject var model: Monitor
    func option(_ m: Metric, menu: Bool) -> some View {
        let key = m.rawValue
        return Toggle(m.short, isOn:Binding(get:{ (menu ? model.menu : model.dashboard).contains(key) },set:{ enabled in
            var list = menu ? model.menu : model.dashboard
            if enabled { list.append(key) } else { list.removeAll { $0 == key } }
            if menu { model.menu = list }
            else if !list.isEmpty { model.dashboard = list }
        })).toggleStyle(.checkbox)
    }
    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme",selection:$model.look) {
                    ForEach(Look.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                HStack {
                    Text("Palette")
                    Spacer()
                    ForEach(Palette.allCases,id:\.self) { palette in
                        Button { model.palette = palette } label: {
                            HStack(spacing:6) {
                                HStack(spacing:-3) {
                                    ForEach(0..<3,id:\.self) { i in Circle().fill(palette.colors[i]).frame(width:12,height:12) }
                                }
                                Text(palette.rawValue)
                            }.padding(.horizontal,11).padding(.vertical,8)
                                .background(.quaternary.opacity(0.5),in:Capsule())
                                .overlay(Capsule().strokeBorder(model.palette == palette ? Color.accentColor : .clear,lineWidth:1.5))
                        }.buttonStyle(.plain)
                    }
                }
                Picker("Chart style", selection:$model.style) {
                    ForEach(ChartStyle.allCases, id:\.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                Picker("Chart background", selection:$model.texture) {
                    ForEach(Texture.allCases, id:\.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
            }
            Section("Menu bar") {
                HStack {
                    Text("Live readings")
                    Spacer()
                    ForEach(Metric.primary.prefix(3)) { option($0,menu:true) }
                }
                Text("Click once for the dashboard, twice for Performance. Turn off all readings to show just the icon.").foregroundStyle(.secondary).font(.callout)
            }
            Section("Dashboard") {
                Toggle("Open on hover after one second",isOn:$model.hoverEnabled)
                HStack {
                    Text("Graphs")
                    Spacer()
                    ForEach(Metric.allCases) { option($0,menu:false) }
                }
                Picker("Layout",selection:$model.focus) {
                    Text("CPU and GPU focus").tag(true)
                    Text("Compact").tag(false)
                }.pickerStyle(.segmented)
                Picker("Top CPU applications",selection:$model.topCount) {
                    Text("One").tag(1)
                    Text("Two").tag(2)
                }.pickerStyle(.segmented)
                Toggle("Show expanded details",isOn:$model.expanded)
                HStack {
                    Text("Move across any graph to compare readings at one moment. Click it to open Performance.").font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Show Preview") { model.preview?() }
                }
            }
            Section("General") {
                Toggle("Open at login",isOn:Binding(get:{model.login},set:model.setLogin))
                if let message = model.loginMessage {
                    Text(message).foregroundStyle(.secondary)
                    Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
                }
                Button("Quit SysEye") { NSApp.terminate(nil) }
            }
        }.formStyle(.grouped).scrollContentBackground(.hidden)
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in model.checkLogin() }
    }
}

