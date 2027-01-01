import Foundation
@main struct Probe {
    static func main() {
        precondition(statusAction(clicks:1,mode:.closed) == .openDashboard)
        precondition(statusAction(clicks:1,mode:.clicked) == .closeDashboard)
        precondition(statusAction(clicks:1,mode:.hover) == .openDashboard)
        for mode in [DashboardMode.closed,.hover,.clicked] {
            precondition(statusAction(clicks:2,mode:mode) == .openWindow)
        }
        print("Menu click routing passed")
        let samples = (0..<120).map { Sample(date:Date(timeIntervalSince1970:Double($0))) }
        precondition(dashboardDate(in:[],slot:0) == nil)
        precondition(dashboardDate(in:samples,slot:0) == samples[90].date)
        precondition(dashboardDate(in:samples,slot:29) == samples[119].date)
        precondition(dashboardDate(in:samples,slot:30) == nil)
        precondition(dashboardDate(in:Array(samples.prefix(3)),slot:0) == samples[0].date)
        precondition(dashboardDate(in:Array(samples.prefix(3)),slot:6) == samples[1].date)
        precondition(dashboardDate(in:Array(samples.prefix(3)),slot:7) == samples[2].date)
        print("Dashboard history alignment passed")
        let hw = Hardware()
        print(hw.chip, hw.kinds, hw.gpuCores ?? -1)
        let sampler = Sampler()
        let processSampler = ProcessSampler()
        let startBench = Date()
        for _ in 0..<30 { _ = sampler.collect() }
        print("Graph-only mean ms", -startBench.timeIntervalSinceNow * 1000 / 30)
        for _ in 0..<4 {
            let start = Date()
            let s = sampler.collect()
            let rows = processSampler.collect()
            print("ms", -start.timeIntervalSinceNow*1000, "processes", rows.count, "cpu",s.cpu ?? -1,"cpu sum",rows.compactMap(\.cpu).reduce(0,+), "mem", s.memory ?? -1, "gpu",s.gpu ?? -1, "gpu sum", rows.compactMap(\.gpu).reduce(0,+), "swap",s.swap ?? -1, "disk",s.read ?? -1,"network",s.down ?? -1)
            precondition(s.memory.map { (0...100).contains($0) } == true)
            precondition(!rows.isEmpty && Set(rows.map(\.id)).count == rows.count)
            if s.cpu != nil { precondition(s.cores.count == ProcessInfo.processInfo.processorCount && s.cores.allSatisfy { (0...100).contains($0) }) }
            Thread.sleep(forTimeInterval: 1)
        }
        let model = Monitor()
        precondition(model.page == .performance)
        model.visible = true
        model.start()
        func wait(_ delay: Double) { RunLoop.current.run(until:Date(timeIntervalSinceNow:delay)) }
        wait(0.55)
        precondition(model.latest.cpu != nil && model.rows.isEmpty)
        model.page = .processes
        wait(0.55)
        precondition(model.rows.contains { $0.cpu != nil })
        model.page = .performance
        wait(1.2)
        precondition(model.rows.isEmpty)
        model.page = .processes
        model.visible = false
        wait(0.4)
        precondition(model.rows.isEmpty)
        print("On-demand process sampling passed")
    }
}
