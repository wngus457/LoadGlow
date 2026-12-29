import AppKit

struct AppUsage: Identifiable {
    let app: NSRunningApplication
    /// 1.0 is one full core, as in Activity Monitor, so busy apps can exceed 100%.
    var cpu = 0.0
    var memory: Int64 = 0

    var id: pid_t { app.processIdentifier }
}

/// The five largest items. While `held` is set, those items keep their places and only leave when they are gone.
func topFive<T: Identifiable>(_ items: [T], by value: (T) -> Double, holding held: [T.ID]? = nil) -> [T] {
    if let held { return held.compactMap { id in items.first { $0.id == id } } }
    return Array(items.sorted { value($0) > value($1) }.prefix(5))
}

/// The innermost of `bundles` that contains `path`, so a browser's helper processes count toward the browser.
func owningBundle(of path: String, among bundles: Set<String>) -> String? {
    var path = path as NSString
    while path.length > 1 {
        if bundles.contains(path as String) { return path as String }
        path = path.deletingLastPathComponent as NSString
    }
    return nil
}

enum QuitStage {
    case idle, waiting, stuck

    /// An app may be asking to save, so forcing is offered only after a while, and the request expires.
    init(requested: Date?, now: Date = Date()) {
        switch requested.map({ now.timeIntervalSince($0) }) {
        case .some(..<5): self = .waiting
        case .some(..<30): self = .stuck
        default: self = .idle
        }
    }
}

@MainActor
final class AppRanking: ObservableObject {
    @Published private(set) var byCPU: [AppUsage] = []
    @Published private(set) var byMemory: [AppUsage] = []
    /// False only until the first CPU values, about half a second after the panel first opens.
    @Published private(set) var hasLoaded = false
    @Published private var quitRequests: [pid_t: Date] = [:]

    /// Set while the pointer is over the lists, so a row cannot move under a click.
    var holdsOrder = false

    private var last: (cpuTime: [pid_t: UInt64], at: UInt64)?

    /// Samples until cancelled. Reading every process is too costly to do while the panel is closed.
    func run() async {
        // The lists from last time stay up until the first new values, so they do not flash empty.
        last = nil
        holdsOrder = false
        refresh()
        // CPU usage needs two samples, so take the second one early.
        try? await Task.sleep(for: .milliseconds(500))
        while !Task.isCancelled {
            refresh()
            try? await Task.sleep(for: .seconds(2))
        }
    }

    func stage(of usage: AppUsage) -> QuitStage { QuitStage(requested: quitRequests[usage.id]) }

    func quit(_ usage: AppUsage) {
        quitRequests[usage.id] = Date()
        usage.app.terminate()
    }

    func forceQuit(_ usage: AppUsage) {
        quitRequests[usage.id] = Date()
        usage.app.forceTerminate()
    }

    private func refresh() {
        let at = mach_absolute_time()
        let processes = readProcesses()
        let elapsed = last.map { Double(at - $0.at) }

        var usages: [pid_t: AppUsage] = [:]
        let findOwner = appFinder()
        for process in processes {
            guard let app = findOwner(process.pid) else { continue }
            var usage = usages[app.processIdentifier] ?? AppUsage(app: app)
            usage.memory += process.memory
            if let elapsed, let before = last?.cpuTime[process.pid], process.cpuTime > before {
                usage.cpu += Double(process.cpuTime - before) / elapsed
            }
            usages[app.processIdentifier] = usage
        }

        let all = Array(usages.values)
        if last != nil {
            byCPU = topFive(all, by: \.cpu, holding: holdsOrder && !byCPU.isEmpty ? byCPU.map(\.id) : nil)
            if !hasLoaded { hasLoaded = true }
        }
        byMemory = topFive(all, by: { Double($0.memory) }, holding: holdsOrder ? byMemory.map(\.id) : nil)
        quitRequests = quitRequests.filter { usages[$0.key] != nil }
        last = (Dictionary(uniqueKeysWithValues: processes.map { ($0.pid, $0.cpuTime) }), at)
    }
}

/// CPU time is in mach_absolute_time units.
private func readProcesses() -> [(pid: pid_t, cpuTime: UInt64, memory: Int64)] {
    var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
    let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
    return pids.prefix(Int(max(count, 0))).compactMap { pid in
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
        }
        // Fails for other users' processes, which this user could not quit anyway.
        guard result == 0, pid > 0 else { return nil }
        return (pid, info.ri_user_time + info.ri_system_time, Int64(info.ri_phys_footprint))
    }
}

// Private API: finds the app behind processes that live outside its bundle, such as Safari's web pages or
// commands run in Terminal. If macOS drops it, those processes are left out and everything else still works.
private let responsiblePID: (@convention(c) (pid_t) -> pid_t)? =
    dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        .map { unsafeBitCast($0, to: (@convention(c) (pid_t) -> pid_t).self) }

private func appFinder() -> (pid_t) -> NSRunningApplication? {
    // Parts of macOS such as Finder and Dock restart when quit, so they are not listed.
    // Nor is this app: it is only busy because the panel is open, and it has its own quit button.
    let apps = NSWorkspace.shared.runningApplications.filter {
        guard let path = $0.bundleURL?.path, !path.hasPrefix("/System/Library/"), $0 != .current else { return false }
        return $0.activationPolicy == .regular
            || $0.activationPolicy == .accessory && !path.dropLast(4).contains(".app/")
    }
    let byPID = Dictionary(uniqueKeysWithValues: apps.map { ($0.processIdentifier, $0) })
    let byPath = Dictionary(apps.map { ($0.bundleURL!.path, $0) }, uniquingKeysWith: { first, _ in first })
    let paths = Set(byPath.keys)

    func direct(_ pid: pid_t) -> NSRunningApplication? {
        if let app = byPID[pid] { return app }
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return owningBundle(of: String(cString: buffer), among: paths).flatMap { byPath[$0] }
    }
    return { pid in
        direct(pid) ?? responsiblePID.flatMap { $0(pid) }.flatMap { $0 > 0 && $0 != pid ? direct($0) : nil }
    }
}
