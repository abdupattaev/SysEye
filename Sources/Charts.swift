import SwiftUI

struct Plot: View {
    let samples: [Double?]
    let color: Color
    var grid = false
    var maximum: Double = 100
    var capacity = 60
    var second: [Double?] = []
    var style = ChartStyle.area
    var texture = Texture.dots

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            guard w > 6 && h > 6 else { return }
            let big = grid && w > 340
            let radius: CGFloat = big ? 4 : 2.6
            let gap = radius + 1
            let dx = (w - gap*2)/Double(capacity-1)
            if grid && texture != .plain {
                var guides = Path()
                let n = big ? 4 : 2
                for i in 0...n {
                    let y = gap + CGFloat(i)*(h-2*gap)/CGFloat(n)
                    guides.move(to: CGPoint(x:gap,y:y)); guides.addLine(to: CGPoint(x:w-gap,y:y))
                }
                if texture == .grid {
                    let count = big ? 12 : 6
                    for i in 0...count {
                        let x = gap + CGFloat(i)*(w-2*gap)/CGFloat(count)
                        guides.move(to: CGPoint(x:x,y:gap)); guides.addLine(to: CGPoint(x:x,y:h-gap))
                    }
                } else {
                    // One dashed stroke per row, no texture images or per-dot views.
                    var dots = Path()
                    let stride: CGFloat = big ? 13 : 10
                    var y = gap + stride
                    while y < h - gap {
                        dots.move(to:CGPoint(x:gap,y:y))
                        dots.addLine(to:CGPoint(x:w-gap,y:y))
                        y += stride
                    }
                    context.stroke(dots,with:.color(.secondary.opacity(0.25)),
                                   style:StrokeStyle(lineWidth:1.45,lineCap:.round,dash:[0.1,stride-0.1]))
                }
                context.stroke(guides, with: .color(.secondary.opacity(0.2)), lineWidth: 0.7)
            }
            func draw(_ values: [Double?], _ tint: Color, _ secondary: Bool = false) {
                guard !values.isEmpty else { return }
                var path = Path(), first: CGPoint?, last: CGPoint?
                var bars = Path()
                let gradient = Gradient(colors: [tint.opacity(0.46), tint.opacity(0.22), tint.opacity(0.035)])
                func finish() {
                    guard let a = first, let b = last else { return }
                    if style == .area {
                        var fill = path
                        fill.addLine(to: CGPoint(x:b.x,y:h)); fill.addLine(to: CGPoint(x:a.x,y:h)); fill.closeSubpath()
                        context.fill(fill, with: .linearGradient(gradient,startPoint:CGPoint(x:0,y:0),endPoint:CGPoint(x:0,y:h)))
                    }
                    context.stroke(path, with: .color(tint), style: StrokeStyle(lineWidth: big ? 2.5 : 1.85, lineCap: .round, lineJoin: .round))
                    path = Path(); first = nil; last = nil
                }
                for (i, value) in values.suffix(capacity).enumerated() {
                    guard let value else { finish(); continue }
                    let x = gap + dx*Double(i+max(0,capacity-values.count))
                    let y = gap + (h-2*gap)*(1-min(1,max(0,value/maximum)))
                    if style == .bars {
                        let bw = min(dx*0.76, 14, 2*gap)
                        let width = second.isEmpty ? bw : bw*0.48
                        let left = x - bw/2 + (secondary ? bw-width : 0)
                        let height = max(1.5,h-y-gap)
                        let rect = CGRect(x:left,y:h-gap-height,width:width,height:height)
                        bars.addRoundedRect(in:rect,cornerSize:CGSize(width:width*0.42,height:width*0.42))
                        continue
                    }
                    let p = CGPoint(x:x,y:y)
                    if let a = last {
                        let mid = (a.x+x)/2
                        path.addCurve(to:p,control1: CGPoint(x:mid,y:a.y), control2: CGPoint(x:mid,y:y))
                    } else { first = p; path.move(to:p) }
                    last = p
                }
                if style == .bars {
                    context.fill(bars,with:.linearGradient(Gradient(colors:[tint,tint.opacity(0.54)]),
                                                            startPoint:.zero,endPoint:CGPoint(x:0,y:h)))
                    return
                }
                let end = last
                finish()
                if let end {
                    let dot = CGRect(x:end.x-radius,y:end.y-radius,width:2*radius,height:2*radius)
                    context.fill(Path(ellipseIn:dot.insetBy(dx:-radius,dy:-radius)),with:.color(tint.opacity(0.16)))
                    context.fill(Path(ellipseIn:dot),with:.color(tint))
                    if big { context.stroke(Path(ellipseIn:dot),with:.color(.white.opacity(0.85)),lineWidth:1.4) }
                }
            }
            draw(samples, color)
            draw(second, .orange, true)
        }.accessibilityHidden(true)
    }
}

struct Tile: View {
    @ObservedObject var model: Monitor
    let metric: Metric
    var active = false
    var compact = false
    var featured = false
    @LocalState private var hover: Int?
    @LocalState private var over = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        let tint = model.color(metric)
        let values = model.history.suffix(30).map { $0.value(metric) }
        let capacity = min(30,max(8,values.count))
        let value = model.latest.value(metric)
        let measured = values.compactMap { $0 }
        let normal = metric == .swap && value != nil ? bytes(Double(model.latest.host.swap)) : metric.label(value)
        let index = (hover ?? -1) - capacity + values.count
        let inspect = values.indices.contains(index) && values[index] != nil
        VStack(alignment:.leading,spacing:compact ? 3 : 6) {
            HStack(spacing:6) {
                Image(systemName:metric.symbol).foregroundStyle(tint)
                Text(metric.rawValue).foregroundStyle(.secondary)
                Spacer(minLength:1)
                if featured {
                    if inspect, let hover {
                        Text(hover == capacity-1 ? "Now" : "\(capacity-1-hover)s ago").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("Peak \(percent(measured.max()))").font(.caption).foregroundStyle(.secondary)
                    }
                } else if !compact && (active || over) {
                    Image(systemName:active ? "checkmark.circle.fill" : "arrow.up.right").foregroundStyle(tint)
                }
            }.font(.system(size:featured ? 13 : 12,weight:.medium))
            Text(inspect ? metric.label(values[index]) : normal)
                .font(.system(size:featured ? 29 : compact ? 18 : 22,weight:.semibold,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.66).monospacedDigit().contentTransition(.numericText())
            GeometryReader { geo in
                Plot(samples:values,color:tint,grid:featured,
                     maximum:metric.isRate ? max(1024,(measured.max() ?? 0)*1.15) : 100,
                     capacity:capacity,style:model.style,texture:model.texture)
                if inspect, let hover {
                    Rectangle().fill(tint.opacity(0.55)).frame(width:1)
                        .offset(x:3.6 + CGFloat(hover)*max(0,geo.size.width-7.2)/CGFloat(capacity-1))
                        .allowsHitTesting(false)
                }
            }.frame(height:featured ? 68 : compact ? 23 : 37)
            .contentShape(Rectangle())
            .overlay {
                if featured {
                    GeometryReader { geo in
                        Color.clear.contentShape(Rectangle()).onContinuousHover { phase in
                            if case let .active(p) = phase {
                                let fraction = min(1,max(0,(p.x-3.6)/max(1,geo.size.width-7.2)))
                                let next = Int((fraction*CGFloat(capacity-1)).rounded())
                                if next != hover { hover = next }
                            } else { hover = nil }
                        }
                    }
                }
            }
        }
        .padding(.horizontal,compact ? 10 : 13).padding(.top,11).padding(.bottom,8)
        .frame(maxWidth:.infinity,alignment:.leading)
        .background {
            RoundedRectangle(cornerRadius:15).fill(
                LinearGradient(colors:[tint.opacity(active ? 0.17 : over ? 0.12 : featured ? 0.09 : 0.045),
                                       tint.opacity(active ? 0.04 : 0.012)],startPoint:.topLeading,endPoint:.bottomTrailing))
                .background(.background.opacity(0.48),in:RoundedRectangle(cornerRadius:15))
        }
        .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(active || over ? tint.opacity(0.64) : .primary.opacity(0.1),lineWidth:active ? 1.5 : 1))
        .contentShape(Rectangle())
        .onHover { inside in
            withAnimation(reduce ? nil : .easeOut(duration:0.14)) { over = inside }
            if !inside { hover = nil }
        }
    }
}

struct Overview: View {
    @ObservedObject var model: Monitor
    var body: some View {
        HStack(spacing: 10) {
            ForEach(Metric.primary) { metric in
                Button { model.show(metric) } label: {
                    Tile(model:model,metric:metric,active:model.page == .performance &&
                         (model.selected == metric || (model.selected == .swap && metric == .memory)))
                }.buttonStyle(.plain).help("Show \(metric.rawValue) performance")
            }
        }
    }
}

struct DetailChart: View {
    let samples: [Sample]
    let metric: Metric
    let capacity: Int
    let tint: Color
    let style: ChartStyle
    let texture: Texture
    @LocalState private var position: Int?
    var body: some View {
        let lines = samples.map { s in metric == .disk ? s.read : metric == .network ? s.down : s.value(metric) }
        let second: [Double?] = metric.isRate ? samples.map { metric == .disk ? $0.write : $0.up } : []
        let cap = metric.isRate ? max(1024,((lines+second).compactMap{$0}.max() ?? 0)*1.12) : 100
        HStack(alignment:.top,spacing:12) {
            VStack(spacing:8) {
                GeometryReader { geo in
                    let width = max(1,geo.size.width-10)
                    let height = max(1,geo.size.height-10)
                    ZStack(alignment:.topLeading) {
                        Plot(samples:lines,color:tint,grid:true,maximum:cap,capacity:capacity,second:second,style:style,texture:texture)
                        if let position {
                            let i = position - capacity + samples.count
                            if samples.indices.contains(i) {
                                let x = 5 + width*CGFloat(position)/CGFloat(capacity-1)
                                Rectangle().fill(.secondary.opacity(0.38)).frame(width:1).offset(x:x)
                                if let v = lines[i] {
                                    Circle().fill(tint).frame(width:9,height:9).overlay(Circle().stroke(.white,lineWidth:1.6))
                                        .offset(x:x-4.5,y:0.5+height*(1-min(1,v/cap)))
                                }
                                tooltip(samples[i])
                                    .offset(x:x > width-174 ? x-162 : x+11,y:8)
                            }
                        }
                    }.contentShape(Rectangle())
                    .onContinuousHover { phase in
                        if case let .active(p) = phase {
                            let next = Int((min(1,max(0,(p.x-5)/width))*CGFloat(capacity-1)).rounded())
                            if position != next { position = next }
                        } else { position = nil }
                    }
                }
                HStack {
                    Text("\(capacity)s ago")
                    Spacer()
                    Text("\(capacity/2)s ago")
                    Spacer()
                    Text("Now")
                }
            }
            VStack(alignment:.trailing) {
                ForEach((0...4).reversed(),id:\.self) { i in
                    Text(metric.label(cap*Double(i)/4))
                    if i != 0 { Spacer() }
                }
            }.padding(.bottom,22)
        }.font(.caption).foregroundStyle(.secondary).monospacedDigit()
    }

    private func tooltip(_ s:Sample) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Text(s.date,format:.dateTime.hour().minute().second()).foregroundStyle(.secondary)
            if metric == .cpu || metric == .gpu {
                reading("CPU",percent(s.cpu,detail:true))
                reading("GPU",percent(s.gpu,detail:true))
            } else if metric == .network {
                reading("Down",rate(s.down))
                reading("Up",rate(s.up))
            } else if metric == .disk {
                reading("Read",rate(s.read))
                reading("Write",rate(s.write))
            } else {
                reading(metric.rawValue,percent(s.value(metric),detail:true))
            }
        }.padding(10).frame(width:150).font(.callout).monospacedDigit()
            .background(.regularMaterial,in:RoundedRectangle(cornerRadius:12))
            .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(.primary.opacity(0.1)))
            .shadow(color:.black.opacity(0.08),radius:6,y:3).allowsHitTesting(false)
    }

    private func reading(_ label:String, _ value:String) -> some View {
        HStack {
            Text(label)
            Spacer(minLength:4)
            Text(value).fontWeight(.semibold).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.75)
        }
    }
}

struct ProcessResources: View {
    @ObservedObject var model: Monitor
    @LocalState private var highlighted: Metric?
    var body: some View {
        VStack(spacing:3) {
            ForEach(Metric.primary) { metric in
                let tint = model.color(metric)
                let points = model.history.suffix(30).map { $0.value(metric) }
                let peak = points.compactMap { $0 }.max() ?? 0
                Button { model.show(metric) } label: {
                    HStack(spacing:5) {
                        VStack(alignment:.leading,spacing:2) {
                            Text(metric.rawValue).font(.callout.weight(.medium)).foregroundStyle(.secondary)
                            Text(metric.label(model.latest.value(metric)))
                                .font(.system(size:13,weight:.semibold,design:.rounded)).monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(0.72)
                        }.frame(maxWidth:.infinity,alignment:.leading)
                        Plot(samples:points,color:tint,maximum:metric.isRate ? max(1024,peak*1.15) : 100,
                             capacity:max(8,points.count),style:model.style)
                            .frame(width:58,height:29)
                    }.padding(.horizontal,9).frame(minHeight:38,idealHeight:50,maxHeight:54)
                        .background(tint.opacity(highlighted == metric ? 0.15 : 0.05),in:RoundedRectangle(cornerRadius:11))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).help("Show \(metric.rawValue) performance")
                    .onHover { inside in highlighted = inside ? metric : nil }
            }
        }.padding(.vertical,3)
    }
}
