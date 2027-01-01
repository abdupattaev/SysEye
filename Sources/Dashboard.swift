import SwiftUI

// One material for the whole panel. Cards use translucent fills over it.
struct Aurora: View {
    @Environment(\.colorScheme) private var scheme
    let accent: Color
    var body: some View {
        let dark = scheme == .dark
        LinearGradient(colors: dark
            ? [Color(red:0.17,green:0.09,blue:0.38),Color(red:0.043,green:0.032,blue:0.15)]
            : [Color(red:0.91,green:0.91,blue:1),Color(red:0.95,green:0.96,blue:1)],
            startPoint:.top,endPoint:.bottom)
            .opacity(0.94)
            .overlay(RadialGradient(colors:[accent.opacity(dark ? 0.28 : 0.20),.clear],
                                    center:.topLeading,startRadius:0,endRadius:315))
            .overlay(RadialGradient(colors:[.purple.opacity(dark ? 0.33 : 0.15),.clear],
                                    center:.trailing,startRadius:0,endRadius:370))
            .allowsHitTesting(false)
    }
}

struct ActionPill: ButtonStyle {
    var prominent = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.isEnabled) private var enabled
    @LocalState private var over = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size:13,weight:.semibold,design:.rounded))
            .foregroundStyle(prominent ? Color.white : .primary)
            .padding(.horizontal,16).frame(height:38)
            .background {
                if prominent {
                    Capsule().fill(LinearGradient(colors:[Color(red:0.08,green:0.48,blue:0.88),.indigo],
                        startPoint:.topLeading,endPoint:.bottomTrailing))
                        .shadow(color:.indigo.opacity(over ? 0.36 : 0.2),radius:over ? 8 : 4,y:3)
                } else { Capsule().fill(.primary.opacity(over ? 0.14 : 0.075)) }
            }
            .overlay(Capsule().strokeBorder(.white.opacity(prominent ? 0.32 : 0.14)))
            .brightness(over && prominent ? 0.055 : 0)
            .opacity(enabled ? 1 : 0.5)
            .scaleEffect(reduce ? 1 : configuration.isPressed ? 0.96 : over ? 1.025 : 1)
            .animation(reduce ? nil : .snappy(duration:0.2),value:configuration.isPressed)
            .onHover { value in withAnimation(reduce ? nil : .easeOut(duration:0.15)) { over = value } }
    }
}

struct MeterBadge: View {
    let symbol: String
    let tint: Color
    var side: CGFloat = 27
    var body: some View {
        let shape = RoundedRectangle(cornerRadius:side*0.31,style:.continuous)
        Image(systemName:symbol).font(.system(size:side*0.54,weight:.semibold))
            .foregroundStyle(.white).frame(width:side,height:side)
            .background(shape.fill(tint.gradient))
            .overlay(shape.strokeBorder(.white.opacity(0.32),lineWidth:0.7))
            .shadow(color:tint.opacity(0.22),radius:3,y:2)
    }
}

private struct DashboardCard: View {
    let metric: Metric
    let history: [Sample]
    let tint: Color
    let featured: Bool
    let style: ChartStyle
    let texture: Texture
    @Binding var highlighted: Metric?
    @Binding var cursor: Date?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var active: Bool { highlighted == metric }

    var body: some View {
        let series = history.suffix(30)
        let values = series.map { $0.value(metric) }
        let index = cursor.flatMap { t in series.firstIndex { $0.date == t } }
        let sample = index.map { history[$0] } ?? series.last ?? Sample()
        let value = sample.value(metric)
        let label = metric == .swap && value != nil ? bytes(Double(sample.host.swap)) : metric.label(value)
        let shape = RoundedRectangle(cornerRadius:18,style:.continuous)
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:7) {
                MeterBadge(symbol:metric.symbol,tint:tint,side:featured ? 29 : 24)
                Text(metric.rawValue).font(.system(size:13,weight:.semibold))
                Spacer(minLength:0)
                if active && metric == .disk {
                    // The separate Cleanup button is layered over this space.
                    Color.clear.frame(width:70,height:20)
                } else if active {
                    Image(systemName:"arrow.up.right.circle.fill").font(.system(size:18))
                        .foregroundStyle(tint).transition(.opacity)
                } else if !metric.isRate, let value {
                    ZStack {
                        Circle().stroke(tint.opacity(0.17),lineWidth:3.5)
                        Circle().trim(from:0,to:min(1,max(0,value/100)))
                            .stroke(tint,style:StrokeStyle(lineWidth:3.5,lineCap:.round))
                            .rotationEffect(.degrees(-90))
                            .animation(reduce || cursor != nil ? nil : .easeOut(duration:0.24),value:value)
                    }.frame(width:18,height:18)
                }
            }
            HStack(alignment:.lastTextBaseline,spacing:4) {
                Text(label).font(.system(size:featured ? 28 : 19,weight:.semibold,design:.rounded))
                    .lineLimit(1).minimumScaleFactor(0.72).monospacedDigit()
                if featured, let peak = values.compactMap({$0}).max() {
                    Spacer(minLength:1)
                    Text("Peak \(percent(peak))").font(.caption).foregroundStyle(.secondary)
                }
            }.padding(.top,featured ? 6 : 4)
            chart(series,values,index)
                .frame(height:featured ? 54 : 26).padding(.top,3)
        }.padding(.horizontal,12).padding(.top,11).padding(.bottom,8)
            .frame(maxWidth:.infinity,alignment:.leading)
            .background(shape.fill(scheme == .dark ? Color.white.opacity(0.085) : .white.opacity(0.8)))
            .background(shape.fill(tint.opacity(active ? 0.23 : 0.04)))
            .overlay(shape.strokeBorder(active ? tint.opacity(0.82) : .white.opacity(scheme == .dark ? 0.15 : 0.85),
                                        lineWidth:active ? 1.4 : 0.8))
            .shadow(color:active ? tint.opacity(0.14) : .black.opacity(0.035),radius:active ? 6 : 2,y:2)
            .scaleEffect(active && !reduce ? 1.014 : 1)
            .contentShape(shape)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel("\(metric.rawValue), \(label)")
            .accessibilityHint("Open in Performance")
    }

    private func chart(_ series: ArraySlice<Sample>, _ values:[Double?], _ index:Int?) -> some View {
        let cap = max(8,values.count)
        let maxY = metric.isRate ? max(1024,(values.compactMap{$0}.max() ?? 0)*1.15) : 100
        return GeometryReader { geo in
            let width = max(1,geo.size.width-7.2)
            let height = max(1,geo.size.height-7.2)
            ZStack(alignment:.topLeading) {
                Plot(samples:values,color:tint,grid:featured,maximum:maxY,capacity:cap,style:style,texture:texture)
                if let index {
                    let x = 3.6 + width*CGFloat(cap-series.endIndex+index)/CGFloat(cap-1)
                    Rectangle().fill(tint.opacity(0.5)).frame(width:1).offset(x:x)
                    if let value = series[index].value(metric) {
                        Circle().fill(tint).frame(width:8,height:8).overlay(Circle().stroke(.white,lineWidth:1.5))
                            .position(x:x,y:3.6+height*(1-min(1,value/maxY)))
                    }
                }
            }.contentShape(Rectangle()).onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    let slot = Int((min(1,max(0,(point.x-3.6)/width))*CGFloat(cap-1)).rounded())
                    if let date = dashboardDate(in:history,slot:slot), date != cursor { cursor = date }
                case .ended:
                    if active { cursor = nil }
                }
            }
        }
    }
}

struct Preview: View {
    @ObservedObject var model: Monitor
    var availableHeight: CGFloat = 760
    @LocalState private var highlighted: Metric?
    @LocalState private var cursor: Date?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let shape = RoundedRectangle(cornerRadius:26,style:.continuous)
        ViewThatFits(in:.vertical) {
            content.fixedSize(horizontal:false,vertical:true)
            ScrollView { content }.frame(height:availableHeight)
        }.frame(width:model.focus ? 414 : 390).frame(maxHeight:availableHeight)
            .fixedSize(horizontal:false,vertical:true)
            .background(Aurora(accent:model.color(.cpu)))
            .background(Background(material:.popover))
            .clipShape(shape).overlay(shape.strokeBorder(.white.opacity(0.22)))
            .onChange(of:model.history.last?.date) {
                if let cursor, !model.history.suffix(30).contains(where:{$0.date == cursor}) { self.cursor = nil }
            }
    }

    private var content: some View {
        let metrics = [Metric.cpu,.gpu,.memory,.swap,.disk,.network].filter { model.dashboard.contains($0.rawValue) }
        let featured = metrics.filter { model.focus && ($0 == .cpu || $0 == .gpu) }
        let others = metrics.filter { !featured.contains($0) }
        return VStack(spacing:10) {
            header
            if !featured.isEmpty { row(featured,featured:true) }
            ForEach(Array(stride(from:0,to:others.count,by:2)),id:\.self) { start in
                row(Array(others.dropFirst(start).prefix(2)),featured:false)
            }
            detailStrip
            if model.expanded { details }
            topApps
            footer
        }.padding(15)
    }

    private var header: some View {
        HStack(spacing:8) {
            Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:40,height:40)
            VStack(alignment:.leading,spacing:1) {
                HStack(spacing:7) {
                    Text("SysEye").font(.system(size:18,weight:.bold,design:.rounded))
                    Circle().fill(.green).frame(width:7,height:7).accessibilityLabel("Live")
                }
                Text("\(model.hardware.chip)  ·  \(ProcessInfo.processInfo.physicalMemory / 1073741824) GB")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button { model.expanded.toggle() } label: {
                Image(systemName:"chevron.down").rotationEffect(.degrees(model.expanded ? 180 : 0))
                    .animation(reduce ? nil : .easeOut(duration:0.2),value:model.expanded).frame(width:21,height:21)
            }.help(model.expanded ? "Collapse details" : "Expand details")
                .accessibilityLabel(model.expanded ? "Collapse details" : "Expand details")
            Button { model.open?(.settings) } label: {
                Image(systemName:"gearshape").frame(width:21,height:21)
            }.help("Settings").accessibilityLabel("Settings")
        }.buttonStyle(DashboardTool()).padding(.bottom,2)
    }

    private var footer: some View {
        HStack(spacing:10) {
            Button { model.open?(.cleanup) } label: {
                Label("Cleanup",systemImage:"sparkles").frame(maxWidth:.infinity)
            }.buttonStyle(ActionPill(prominent:true)).help("Review local Trash and SysEye temporary files")
            Button { model.open?(.performance) } label: {
                Label("Performance",systemImage:"chart.xyaxis.line").frame(maxWidth:.infinity)
            }.buttonStyle(ActionPill())
        }
    }

    private func row(_ metrics:[Metric],featured:Bool) -> some View {
        HStack(spacing:10) {
            ForEach(metrics) { m in
                ZStack(alignment:.topTrailing) {
                    Button { model.show(m) } label: {
                        DashboardCard(metric:m,history:model.history,tint:model.color(m),featured:featured,
                                      style:model.style,texture:model.texture,highlighted:$highlighted,cursor:$cursor)
                    }.buttonStyle(.plain)
                    if m == .disk && highlighted == .disk {
                        Button { model.open?(.cleanup) } label: {
                            Text("Cleanup").font(.callout.weight(.semibold))
                                .padding(.horizontal,9).frame(height:24)
                                .background(.primary.opacity(0.09),in:Capsule())
                        }.buttonStyle(.plain).padding(.top,11).padding(.trailing,10)
                            .transition(.opacity)
                    }
                }.onHover { inside in
                    withAnimation(reduce ? nil : .easeOut(duration:0.15)) {
                        if inside { highlighted = m }
                        else if highlighted == m { highlighted = nil; cursor = nil }
                    }
                }
            }
        }
    }

    private var inspected: Sample? {
        guard let cursor else { return nil }
        return model.history.suffix(30).first { $0.date == cursor }
    }

    private var detailStrip: some View {
        let snap = inspected
        let s = snap ?? model.latest
        return HStack(spacing:6) {
            Image(systemName:snap == nil ? (highlighted?.symbol ?? "waveform.path.ecg") : "clock")
                .foregroundStyle(highlighted.map(model.color) ?? .secondary)
            Text(snap == nil ? "Live" : s.date.formatted(date:.omitted,time:.standard))
                .fontWeight(.semibold)
            Spacer(minLength:4)
            Text(context(s)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.78)
        }.font(.system(size:12)).monospacedDigit().frame(height:18).padding(.horizontal,5)
    }

    private func context(_ s:Sample) -> String {
        switch highlighted {
        case .cpu: return "CPU \(percent(s.cpu,detail:true))   ·   \(s.cores.count) cores   ·   GPU \(percent(s.gpu))"
        case .gpu: return "Renderer \(percent(s.renderer))   ·   Tiler \(percent(s.tiler))"
        case .memory: return "\(bytes(Double(s.host.used))) used of \(bytes(Double(s.host.total)))"
        case .swap: return s.host.hasSwap == 0 ? "Swap unavailable" : "\(bytes(Double(s.host.swap))) of \(bytes(Double(s.host.swapTotal))) allocated"
        case .network: return "↓ \(rate(s.down))    ↑ \(rate(s.up))"
        case .disk: return "Read \(rate(s.read))    Write \(rate(s.write))"
        case nil: return "Move across a graph to compare readings"
        }
    }

    private var details: some View {
        let s = inspected ?? model.latest
        return Grid(alignment:.leading,horizontalSpacing:10,verticalSpacing:6) {
            GridRow { Text("Memory"); Spacer(); Text("\(bytes(Double(s.host.used))) of \(bytes(Double(s.host.total)))") }
            GridRow { Text("Disk"); Spacer(); Text("Read \(rate(s.read))    Write \(rate(s.write))") }
            GridRow { Text("Network"); Spacer(); Text("↓ \(rate(s.down))    ↑ \(rate(s.up))") }
        }.font(.callout).monospacedDigit().padding(.horizontal,5)
    }

    private var topApps: some View {
        Button { model.open?(.processes) } label: {
            VStack(spacing:6) {
                HStack {
                    Text("Top CPU apps").font(.callout.weight(.semibold))
                    Spacer()
                    Text("Processes").font(.callout)
                    Image(systemName:"chevron.right").font(.caption.weight(.bold))
                }.foregroundStyle(.secondary)
                ForEach(0..<model.topCount,id:\.self) { i in
                    HStack {
                        if model.topApps.indices.contains(i) {
                            let app = model.topApps[i]
                            ProcessName(row:app)
                            Spacer()
                            ProgressView(value:app.cpu ?? 0,total:100).tint(model.color(.cpu)).frame(width:78)
                            Text(percent(app.cpu,detail:true)).fontWeight(.medium).monospacedDigit().frame(width:55,alignment:.trailing)
                        } else {
                            Text("Measuring CPU usage…").foregroundStyle(.secondary)
                            Spacer()
                        }
                    }.frame(height:22)
                }
            }.padding(.horizontal,12).padding(.vertical,10)
                .background(.white.opacity(scheme == .dark ? 0.075 : 0.58),in:RoundedRectangle(cornerRadius:16))
        }.buttonStyle(.plain)
    }
}

private struct DashboardTool: ButtonStyle {
    @LocalState private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size:14,weight:.medium))
            .padding(5).foregroundStyle(.primary)
            .background(.primary.opacity(configuration.isPressed ? 0.21 : hover ? 0.14 : 0.065),in:Circle())
            .onHover { hover = $0 }
    }
}
