import Foundation
import IOKit

enum Metric: String, CaseIterable, Identifiable {
    case cpu = "CPU", memory = "Memory", gpu = "GPU", disk = "Disk", network = "Network", swap = "Swap"
    var id: String { rawValue }
    var isRate: Bool { self == .disk || self == .network }
    static let primary = Array(allCases.prefix(5))
}

struct ProcessRow: Identifiable {
    struct Key: Hashable { let pid: Int32, birth: UInt64 }
    let id: Key
    var name: String
    let cpu, gpu, memory, disk: Double?
    let threads: Int
    var pid: Int32 { id.pid }
}

struct Sample {
    var date = Date()
    var host = LSHost()
    var cores = [Double]()
    var cpu, gpu, renderer, tiler, read, write, down, up: Double?
    var memory: Double? { host.total > 0 && host.used > 0 ? min(100, Double(host.used)*100/Double(host.total)) : nil }
    var swap: Double? {
        guard host.hasSwap != 0 else { return nil }
        return Double(host.swap)*100/max(1, Double(host.swapTotal))
    }
    func value(_ metric: Metric) -> Double? {
        switch metric {
        case .cpu: cpu
        case .memory: memory
        case .gpu: gpu
        case .disk: read.map { $0 + (write ?? 0) }
        case .network: down.map { $0 + (up ?? 0) }
        case .swap: swap
        }
    }
}

private func services(_ name: String, visit: (io_service_t) -> Void) {
    var iter: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(name), &iter) == KERN_SUCCESS else { return }
    defer { IOObjectRelease(iter) }
    each(iter, visit: visit)
}

private func each(_ iterator: io_iterator_t, visit: (io_registry_entry_t) -> Void) {
    while true {
        let item = IOIteratorNext(iterator)
        if item == 0 { break }
        visit(item)
        IOObjectRelease(item)
    }
}

private func property(_ obj: io_registry_entry_t, _ key: String) -> Any? {
    IORegistryEntryCreateCFProperty(obj, key as CFString, nil, 0)?.takeRetainedValue()
}

struct Hardware {
    var kinds = [Int: String]()
    var chip = "Mac"
    var gpuCores: Int?
    init() {
        let cpus = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus")
        if cpus != 0 {
            defer { IOObjectRelease(cpus) }
            var iter: io_iterator_t = 0
            if IORegistryEntryGetChildIterator(cpus, "IODeviceTree", &iter) == KERN_SUCCESS {
                defer { IOObjectRelease(iter) }
                each(iter) { entry in
                    guard let id = property(entry, "logical-cpu-id") as? Int,
                          let data = property(entry, "cluster-type") as? Data else { return }
                    if data.first == 69 { kinds[id] = "Efficiency" }
                    if data.first == 80 { kinds[id] = "Performance" }
                }
            }
        }
        services("IOAccelerator") { device in
            chip = property(device, "model") as? String ?? chip
            gpuCores = property(device, "gpu-core-count") as? Int
        }
    }
}

private struct GPUClient {
    let pid: Int32
    let time: Double
}

private struct Counters {
    var stamp = ProcessInfo.processInfo.systemUptime
    var host = lsHost()
    var ticks = [LSTicks](repeating: LSTicks(), count: 256)
    var disk = [UInt64: (Double, Double)]()
    var gpu, renderer, tiler: Double?

    init() {
        let n = lsCores(&ticks, 256)
        ticks.removeLast(ticks.count-Int(n))
        services("IOBlockStorageDriver") { device in
            var key: UInt64 = 0
            guard IORegistryEntryGetRegistryEntryID(device, &key) == KERN_SUCCESS,
                  let info = property(device, "Statistics") as? [String: NSNumber],
                  let r = info["Bytes (Read)"], let w = info["Bytes (Write)"] else { return }
            disk[key] = (r.doubleValue, w.doubleValue)
        }
        services("IOAccelerator") { device in
            if let stats = property(device, "PerformanceStatistics") as? [String: Any] {
                gpu = (stats["Device Utilization %"] as? NSNumber)?.doubleValue
                renderer = (stats["Renderer Utilization %"] as? NSNumber)?.doubleValue
                tiler = (stats["Tiler Utilization %"] as? NSNumber)?.doubleValue
            }
        }
    }
}

final class Sampler {
    private var previous: Counters?
    func collect() -> Sample {
        let now = Counters()
        let old = previous
        previous = now
        let dt = max(0.001, now.stamp - (old?.stamp ?? now.stamp))
        var s = Sample(host: now.host, gpu: now.gpu, renderer: now.renderer, tiler: now.tiler)
        if let old {
            var busy = 0.0, total = 0.0
            for (a,b) in zip(now.ticks, old.ticks) {
                let work = Double(a.busy &- b.busy)
                let ticks = work + Double(a.idle &- b.idle)
                s.cores.append(100*work/max(1,ticks))
                busy += work
                total += ticks
            }
            if total > 0 { s.cpu = 100*busy/total }
            if now.host.hasNetwork != 0 && old.host.hasNetwork != 0 {
                s.down = max(0, Double(now.host.received)-Double(old.host.received))/dt
                s.up = max(0, Double(now.host.sent)-Double(old.host.sent))/dt
            }
            for (key, curr) in now.disk {
                guard let prev = old.disk[key] else { continue }
                s.read = (s.read ?? 0) + max(0, curr.0-prev.0)/dt
                s.write = (s.write ?? 0) + max(0, curr.1-prev.1)/dt
            }
        }
        return s
    }
}

private struct ClientClocks {
    let stamp = ProcessInfo.processInfo.systemUptime
    var clients = [UInt64: GPUClient]()
    var clientNames = [Int32: String]()

    init() {
        services("IOAccelerator") { device in
            var iter: io_iterator_t = 0
            guard IORegistryEntryGetChildIterator(device, kIOServicePlane, &iter) == KERN_SUCCESS else { return }
            defer { IOObjectRelease(iter) }
            each(iter) { child in
                var key: UInt64 = 0
                guard let usage = property(child, "AppUsage") as? [[String: Any]], !usage.isEmpty,
                      let owner = property(child, "IOUserClientCreator") as? String, owner.hasPrefix("pid "),
                      let pid = Int32(owner.dropFirst(4).prefix(while: { $0.isNumber })),
                      IORegistryEntryGetRegistryEntryID(child, &key) == KERN_SUCCESS else { return }
                if let comma = owner.firstIndex(of:",") {
                    let name = owner[owner.index(after:comma)...].trimmingCharacters(in:.whitespaces)
                    if !name.isEmpty { clientNames[pid] = name }
                }
                let times = usage.compactMap { ($0["accumulatedGPUTime"] as? NSNumber)?.doubleValue }
                if !times.isEmpty { clients[key] = GPUClient(pid: pid, time: times.reduce(0,+)) }
            }
        }
    }
}

// Created only for the lifetime of a visible Processes page.
final class ProcessSampler {
    private var previous: ClientClocks?
    private var lastUsage = [ProcessRow.Key: (UInt64, UInt64)]()
    private var buffer = [LSProc](repeating: LSProc(), count: 4096)
    func collect() -> [ProcessRow] {
        let now = ClientClocks()
        let old = previous
        previous = now
        let dt = max(0.001,now.stamp - (old?.stamp ?? now.stamp))
        let cores = Double(max(1, ProcessInfo.processInfo.processorCount))
        var gpuTimes = [Int32: Double]()
        if let old {
            // Apple GPU clients report cumulative execution time in nanoseconds.
            // Queues can overlap, so these are estimates independent of the device gauge.
            for (key, curr) in now.clients {
                guard let prev = old.clients[key], curr.pid == prev.pid else { continue }
                gpuTimes[curr.pid, default: 0] += max(0, curr.time-prev.time)/1e7/dt
            }
        }
        var count = lsProcesses(&buffer, Int32(buffer.count))
        if count == buffer.count {
            buffer += Array(repeating: LSProc(), count: buffer.count)
            count = lsProcesses(&buffer, Int32(buffer.count))
        }
        var usage = [ProcessRow.Key: (UInt64, UInt64)]()
        var rows = [ProcessRow]()
        rows.reserveCapacity(Int(count))
        for i in 0..<Int(count) {
            var raw = buffer[i]
            let key = ProcessRow.Key(pid: raw.pid, birth: raw.birth)
            let name = withUnsafeBytes(of: &raw.name) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
            var cpu, io, memory: Double?
            if raw.hasUsage != 0 {
                let bytes = raw.readBytes &+ raw.writtenBytes
                memory = Double(raw.memory)
                if let (t,b) = lastUsage[key], raw.timeNS >= t, bytes >= b {
                    cpu = min(100, Double(raw.timeNS-t)/1e7/dt/cores)
                    io = Double(bytes-b)/dt
                }
                usage[key] = (raw.timeNS,bytes)
            }
            rows.append(ProcessRow(id: key, name: name.isEmpty ? (now.clientNames[raw.pid] ?? "Restricted process") : name, cpu: cpu,
                                   gpu: gpuTimes[raw.pid].map { min(100,$0) }, memory: memory, disk: io, threads: Int(raw.threads)))
        }
        lastUsage = usage
        return rows
    }
}
