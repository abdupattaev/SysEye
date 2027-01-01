import SwiftUI

final class Applications {
    static let shared = Applications()
    private var apps: [Int32: NSRunningApplication] = [:]
    private var stamp = Date.distantPast
    func clear() { apps = [:]; stamp = .distantPast }
    func find(_ pid: Int32) -> NSRunningApplication? {
        if Date().timeIntervalSince(stamp) > 1 {
            apps.removeAll(keepingCapacity: true)
            for app in NSWorkspace.shared.runningApplications { apps[app.processIdentifier] = app }
            stamp = Date()
        }
        return apps[pid]
    }
}

struct ProcessName: View {
    let row: ProcessRow
    var body: some View {
        let app = Applications.shared.find(row.pid)
        HStack(spacing: 9) {
            if let image = app?.icon {
                Image(nsImage: image).resizable().frame(width: 21,height: 21)
            } else {
                Image(systemName: "gearshape.fill").foregroundStyle(.tertiary).frame(width: 21,height: 21)
            }
            Text(app?.localizedName ?? row.name).lineLimit(1).truncationMode(.middle)
        }.help("\(row.name)  •  PID \(row.pid)")
    }
}

struct GaugeCell: View {
    let value: Double?, text: String, tint: Color
    var body: some View {
        Text(text).monospacedDigit().frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, 6).frame(height: 23)
            .background {
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: 4).fill(tint.opacity(0.19))
                        .frame(width: max(0,min(1,(value ?? 0)/100))*geo.size.width)
                }
            }
    }
}
private extension ProcessRow {
    var cpuSort: Double { cpu ?? -1 }
    var gpuSort: Double { gpu ?? -1 }
    var memSort: Double { memory ?? -1 }
    var ioSort: Double { disk ?? -1 }
}
struct Processes: View {
    @ObservedObject var model: Monitor
    @Binding var search: String
    @LocalState private var order = [KeyPathComparator(\ProcessRow.cpuSort, order: .reverse)]
    @LocalState private var selection: ProcessRow.Key?
    @LocalState private var quitting: NSRunningApplication?
    var body: some View {
        let memory = Double(model.latest.host.total)
        let filtered = search.isEmpty ? model.rows : model.rows.filter {
            $0.name.localizedCaseInsensitiveContains(search) || String($0.pid).contains(search) ||
            Applications.shared.find($0.pid)?.localizedName?.localizedCaseInsensitiveContains(search) == true
        }
        let rows = order.first?.keyPath == \ProcessRow.cpuSort && order.first?.order == .reverse
            ? filtered.sorted { a,b in a.cpuSort == b.cpuSort ? a.pid < b.pid : a.cpuSort > b.cpuSort }
            : filtered.sorted(using: order + [KeyPathComparator(\ProcessRow.pid)])
        let selected = selection.flatMap { key in rows.first(where: { $0.id == key }) }
        let app = selected.flatMap { Applications.shared.find($0.pid) }
        VStack(spacing: 10) {
            Table(rows, selection: $selection, sortOrder: $order) {
                TableColumn("Process name", value: \.name) { row in ProcessName(row: row) }
                    .width(min: 140, ideal: 250)
                TableColumn("PID", value: \.pid) { row in Text(String(row.pid)).foregroundStyle(.secondary) }.width(55)
                TableColumn("CPU", value: \.cpuSort) { row in
                    GaugeCell(value: row.cpu, text: percent(row.cpu, detail: true), tint: model.color(.cpu))
                }.width(min: 68, ideal: 88)
                TableColumn("Memory", value: \.memSort) { row in
                    GaugeCell(value: row.memory.map { $0*100/max(1,memory) }, text: bytes(row.memory), tint: model.color(.memory))
                }.width(min: 85, ideal: 106)
                TableColumn("GPU est.", value: \.gpuSort) { row in
                    GaugeCell(value: row.gpu, text: percent(row.gpu, detail: true), tint: model.color(.gpu))
                }.width(min: 75, ideal: 88)
                TableColumn("Disk I/O", value: \.ioSort) { row in
                    Text(rate(row.disk)).monospacedDigit().frame(maxWidth: .infinity,alignment: .trailing)
                }.width(min: 90,ideal: 100)
                TableColumn("Threads", value: \.threads) { row in
                    Text(row.threads > 0 ? String(row.threads) : "—").foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity,alignment: .trailing)
                }.width(65)
            }
            .environment(\.defaultMinListRowHeight, 31)
            .scrollContentBackground(.hidden)
            .background(Color.primary.opacity(0.018), in: RoundedRectangle(cornerRadius: 13))
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.primary.opacity(0.09)))
            .overlay {
                if rows.isEmpty {
                    ContentUnavailableView(search.isEmpty ? "Sampling processes…" : "No matching processes", systemImage: "magnifyingglass")
                }
            }
            HStack {
                Text("\(rows.count) processes").monospacedDigit()
                Text("•")
                Text("CPU is a share of all cores")
                Image(systemName: "info.circle").help("GPU estimates use visible GPU execution time. Overlapping work and different sample intervals can give different totals. A dash means the reading is unavailable.")
                Spacer()
                Button("Quit App…") { quitting = app }
                    .disabled(app == nil || app?.activationPolicy != .regular || app?.isTerminated == true)
                    .help("Select a running application to request a normal quit.")
            }.font(.callout).foregroundStyle(.secondary)
        }
        .alert("Quit \(quitting?.localizedName ?? "application")?", isPresented: Binding(get:{quitting != nil},set:{if !$0 {quitting = nil}})) {
            Button("Cancel",role:.cancel) {}
            Button("Quit",role:.destructive) { _ = quitting?.terminate() }
        } message: { Text("The app can ask you to save unsaved work.") }
    }
}

struct Performance: View {
    @ObservedObject var model: Monitor
    private var metric: Metric { model.selected }
    private var split: Bool { metric == .cpu && model.split }
    private var capacity: Int { min(model.horizon,max(model.history.count,8)) }
    private var samples: ArraySlice<Sample> { model.history.suffix(model.horizon) }

    var body: some View {
        let s = model.latest
        let values = samples.compactMap { $0.value(metric) }
        let tint = model.color(metric)
        VStack(alignment:.leading, spacing:15) {
            HStack(spacing:12) {
                Image(systemName:metric.symbol).font(.title2.weight(.medium)).foregroundStyle(tint)
                    .frame(width:38,height:38).background(tint.opacity(0.1),in:RoundedRectangle(cornerRadius:12))
                VStack(alignment:.leading,spacing:2) {
                    Text(metric.isRate ? "\(metric.rawValue) activity" : "\(metric.rawValue) usage")
                        .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    Text(metric.label(s.value(metric))).font(.system(size:25,weight:.semibold,design:.rounded)).monospacedDigit()
                }
                Divider().frame(height:32).padding(.horizontal,5)
                summary("Average",values.isEmpty ? nil : values.reduce(0,+)/Double(values.count))
                summary("Peak",values.max())
                Spacer(minLength:4)
                if metric == .cpu {
                    Picker("CPU display",selection:$model.split) {
                        Text("Overall").tag(false)
                        Text("All cores").tag(true)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:170)
                } else if metric == .memory || metric == .swap {
                    Picker("Memory display",selection:$model.selected) {
                        Text("Memory").tag(Metric.memory)
                        Text("Swap").tag(Metric.swap)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:160)
                } else if metric.isRate {
                    Label(metric == .disk ? "Read" : "Download",systemImage:"circle.fill").foregroundStyle(tint)
                    Label(metric == .disk ? "Write" : "Upload",systemImage:"circle.fill").foregroundStyle(.orange)
                }
            }
            Group {
                if split { coreGrid }
                else {
                    DetailChart(samples:Array(samples),metric:metric,capacity:capacity,tint:tint,style:model.style,texture:model.texture)
                        .id(metric)
                }
            }.contentShape(Rectangle()).contextMenu {
                if metric == .cpu {
                    Button(split ? "Show overall CPU" : "Split into all cores") { model.split.toggle() }
                }
                Picker("Chart style",selection:$model.style) {
                    ForEach(ChartStyle.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }
            }
            if split {
                HStack {
                    Text("\(capacity) seconds")
                    Spacer()
                    Text("Now")
                }.font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            HStack(alignment:.top,spacing:16) {
                ForEach(stats(s), id: \.0) { pair in
                    VStack(alignment:.leading,spacing:6) {
                        Text(pair.0).foregroundStyle(.secondary).font(.callout)
                        Text(pair.1).font(.system(size:18,weight:.medium,design:.rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }
            }
        }.padding(20)
            .background {
                RoundedRectangle(cornerRadius:20).fill(.background.opacity(0.62))
                    .overlay(RoundedRectangle(cornerRadius:20).fill(LinearGradient(colors:[tint.opacity(0.045),.clear],
                                                                                   startPoint:.topLeading,endPoint:.bottomTrailing)))
            }
            .overlay(RoundedRectangle(cornerRadius:20).strokeBorder(.primary.opacity(0.095)))
    }

    private func summary(_ name:String, _ value:Double?) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(name).foregroundStyle(.secondary).font(.callout)
            Text(metric.label(value)).font(.system(size:15,weight:.medium,design:.rounded)).monospacedDigit().lineLimit(1)
        }.frame(minWidth:62,alignment:.leading)
    }

    private var coreGrid: some View {
        let cores = model.latest.cores
        let count = cores.isEmpty ? ProcessInfo.processInfo.processorCount : cores.count
        let columns = count > 8 ? 5 : 4
        let rows = max(1,(count+columns-1)/columns)
        return GeometryReader { geo in
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:columns),spacing:10) {
                ForEach(0..<count,id:\.self) { i in
                    let kind = model.hardware.kinds[i] ?? "Core"
                    let tint = model.color(kind == "Efficiency" ? .memory : .cpu)
                    VStack(alignment:.leading,spacing:6) {
                        HStack(spacing:4) {
                            Circle().fill(tint).frame(width:6,height:6)
                            Text("\(kind) \(i)").lineLimit(1).minimumScaleFactor(0.66)
                            Spacer(minLength:1)
                            Text(percent(cores.indices.contains(i) ? cores[i] : nil)).monospacedDigit().bold()
                        }.font(.caption)
                        Plot(samples:samples.map { $0.cores.indices.contains(i) ? $0.cores[i] : nil },
                             color:tint,grid:true,capacity:capacity,style:model.style,texture:model.texture)
                    }.padding(9)
                    .frame(height:max(36,(geo.size.height-CGFloat(rows-1)*10)/CGFloat(rows)))
                    .background(tint.opacity(0.045),in:RoundedRectangle(cornerRadius:12))
                    .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(tint.opacity(0.13)))
                }
            }
        }
    }
    private func stats(_ s: Sample) -> [(String,String)] {
        let h = s.host
        func average(_ kind:String) -> String {
            let values = s.cores.indices.filter { model.hardware.kinds[$0] == kind }.map { s.cores[$0] }
            return values.isEmpty ? "—" : percent(values.reduce(0,+)/Double(values.count),detail:true)
        }
        switch metric {
        case .cpu: return [("Processor",model.hardware.chip),("Performance",average("Performance")),("Efficiency",average("Efficiency")),("CPU cores","\(ProcessInfo.processInfo.processorCount)"),("Uptime",Duration.seconds(ProcessInfo.processInfo.systemUptime).formatted(.time(pattern:.hourMinute)))]
        case .memory: return [("In use",bytes(Double(h.used))),("Physical",bytes(Double(h.total))),("Wired",bytes(Double(h.wired))),("Compressed",bytes(Double(h.compressed))),("Swap used",h.hasSwap == 0 ? "—" : bytes(Double(h.swap)))]
        case .swap: return [("Swap used", h.hasSwap == 0 ? "—" : bytes(Double(h.swap))),("Allocated",h.hasSwap == 0 ? "—" : bytes(Double(h.swapTotal))),("Memory used",percent(s.memory))]
        case .gpu: return [("Graphics",model.hardware.chip),("GPU cores",model.hardware.gpuCores.map(String.init) ?? "—"),("Renderer",percent(s.renderer)),("Tiler",percent(s.tiler))]
        case .disk: return [("Read",rate(s.read)),("Write",rate(s.write)),("Peak combined",rate(samples.compactMap{$0.value(.disk)}.max()))]
        case .network: return [("Download",rate(s.down)),("Upload",rate(s.up)),("Received",bytes(Double(h.received))),("Sent",bytes(Double(h.sent)))]
        }
    }
}
