import Foundation

struct CPUTicks {
    var busy: [UInt32]
    var idle: UInt32
}

struct Snapshot {
    var cpu = 0.0
    var memoryUsed: Int64 = 0
    var memoryTotal = Int64(ProcessInfo.processInfo.physicalMemory)

    var memory: Double { Double(memoryUsed) / Double(memoryTotal) }
}

/// Fraction of CPU time spent busy between two samples. Tick counters are 32-bit and wrap.
func cpuUsage(from old: CPUTicks, to new: CPUTicks) -> Double {
    let busy = zip(new.busy, old.busy).reduce(0.0) { $0 + Double($1.0 &- $1.1) }
    let total = busy + Double(new.idle &- old.idle)
    return total > 0 ? busy / total : 0
}

@MainActor
final class SystemStats: ObservableObject {
    @Published private(set) var now = Snapshot()

    private var ticks = readCPUTicks()
    private var timer: Timer?

    init() {
        // CPU usage needs two samples, so wait briefly instead of showing a false 0%.
        Thread.sleep(forTimeInterval: 0.1)
        refresh()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func refresh() {
        var next = now
        if let new = readCPUTicks() {
            if let ticks { next.cpu = cpuUsage(from: ticks, to: new) }
            ticks = new
        }
        if let used = readMemoryUsed() { next.memoryUsed = used }
        now = next
    }
}

// mach_host_self() adds a port reference on every call, so keep one.
private let host = mach_host_self()

func readCPUTicks() -> CPUTicks? {
    var info = host_cpu_load_info()
    var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
        }
    }
    guard result == KERN_SUCCESS else { return nil }
    let (user, system, idle, nice) = info.cpu_ticks
    return CPUTicks(busy: [user, system, nice], idle: idle)
}

/// App memory + wired + compressed, the same sum Activity Monitor calls "Memory Used".
func readMemoryUsed() -> Int64? {
    var info = vm_statistics64()
    var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            host_statistics64(host, HOST_VM_INFO64, $0, &count)
        }
    }
    guard result == KERN_SUCCESS else { return nil }
    let pages = Int64(info.internal_page_count) - Int64(info.purgeable_count)
        + Int64(info.wire_count) + Int64(info.compressor_page_count)
    return pages * Int64(getpagesize())
}
