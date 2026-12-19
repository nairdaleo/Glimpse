#if !APP_STORE // The sandbox can't read other processes, and the App Store doesn't allow private frameworks.
import Darwin
import Foundation
import GlimpseCore

/// Ranks apps by CPU time, energy and network traffic since the previous sample.
/// Used from the sampling queue only, and only while a Top apps card is on screen.
final class TopAppsSampler {
    private struct ProcessUsage {
        var start: UInt64, cpu: UInt64, energy: UInt64, app: String
    }

    private var processes: [pid_t: ProcessUsage] = [:]
    private var processTime: TimeInterval?
    private var network: NetworkUsageSession?
    private var networkTime: TimeInterval?
    private var latest: [TopAppsKind: TopAppsReading] = [:]

    private static let nanosecondsPerTick: Double = {
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        return Double(base.numer) / Double(max(1, base.denom))
    }()

    /// Energy needs the newest layout; older systems fill the part of the structure they know.
    private static let flavour: Int32 = usage(of: getpid(), flavour: RUSAGE_INFO_V6) == nil ? RUSAGE_INFO_V4 : RUSAGE_INFO_V6

    func stop() {
        processes = [:]
        processTime = nil
        network = nil
        networkTime = nil
        latest = [:]
    }

    /// A kind is missing from the result until there are two readings to compare.
    func sample(kinds: Set<TopAppsKind>, now: TimeInterval) -> [TopAppsKind: TopAppsReading] {
        latest = latest.filter { kinds.contains($0.key) }
        if kinds.contains(.cpu) || kinds.contains(.power) {
            sampleProcesses(kinds: kinds, now: now)
        } else { processes = [:]; processTime = nil }
        if kinds.contains(.network) { sampleNetwork(now: now) } else { network = nil; networkTime = nil }
        return latest
    }

    private func sampleProcesses(kinds: Set<TopAppsKind>, now: TimeInterval) {
        // Too short an interval says little; changing a setting samples right away.
        if let processTime, now - processTime < 0.5 { return }
        var pids = [pid_t](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard count > 0 else { return }
        var next: [pid_t: ProcessUsage] = [:]
        var cpu: [(id: String, value: Double)] = [], power: [(id: String, value: Double)] = []
        for pid in pids.prefix(Int(count)) where pid > 0 {
            guard let info = Self.usage(of: pid, flavour: Self.flavour) else { continue } // Protected system process.
            let known = processes[pid].flatMap { $0.start == info.ri_proc_start_abstime ? $0 : nil }
            let usage = ProcessUsage(start: info.ri_proc_start_abstime, cpu: info.ri_user_time &+ info.ri_system_time,
                                     energy: info.ri_energy_nj > 0 ? info.ri_energy_nj : info.ri_billed_energy,
                                     app: known?.app ?? Self.app(of: pid))
            next[pid] = usage
            // A process that started since the last reading counts from zero.
            cpu.append((usage.app, Double(usage.cpu &- min(usage.cpu, known?.cpu ?? 0))))
            power.append((usage.app, Double(usage.energy &- min(usage.energy, known?.energy ?? 0))))
        }
        if let processTime {
            let available = (now - processTime) * 1e9 * Double(ProcessInfo.processInfo.activeProcessorCount)
            if kinds.contains(.cpu) {
                latest[.cpu] = .apps(TopAppsRanking.rank(cpu.map { ($0.id, $0.value * Self.nanosecondsPerTick / available * 100) }, minimum: 0.05))
            }
            if kinds.contains(.power) {
                // Macs that don't report energy per process have nothing to rank.
                latest[.power] = next.values.contains { $0.energy > 0 } ? .apps(TopAppsRanking.rank(power, minimum: 1)) : .unavailable
            }
        }
        processes = next
        processTime = now
    }

    private func sampleNetwork(now: TimeInterval) {
        guard let session = network ?? NetworkUsageSession() else { latest[.network] = .unavailable; return }
        network = session
        if let networkTime, now - networkTime < 0.5 { return }
        let bytes = session.bytesSinceLastRead()
        if let networkTime {
            latest[.network] = .apps(TopAppsRanking.rank(bytes.map { (Self.app(of: $0.key), Double($0.value) / (now - networkTime)) }, minimum: 1))
        }
        networkTime = now
    }

    private static func usage(of pid: pid_t, flavour: Int32) -> rusage_info_v6? {
        var info = rusage_info_v6()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, flavour, $0) }
        }
        return result == 0 ? info : nil
    }

    private static func executable(of pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        return proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 ? String(cString: buffer) : nil
    }

    private static let responsiblePID: (@convention(c) (pid_t) -> pid_t)? =
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") // RTLD_DEFAULT
            .map { unsafeBitCast($0, to: (@convention(c) (pid_t) -> pid_t).self) }

    /// The app a process belongs to. System services such as Safari's web pages live outside
    /// the app they work for, so those are traced to it; command-line tools stay themselves.
    static func app(of pid: pid_t) -> String {
        guard let path = executable(of: pid) else { return "pid \(pid)" }
        if let app = TopAppsRanking.appPath(of: path) { return app }
        if path.contains(".xpc/"), let owner = responsiblePID?(pid), owner > 0, let ownerPath = executable(of: owner) {
            return TopAppsRanking.appPath(of: ownerPath) ?? ownerPath
        }
        return path
    }
}

/// Bytes per process from the private NetworkStatistics framework, the source of `nettop`.
/// Every symbol is looked up at run time: if one is missing the session can't be created
/// and the card says so.
private final class NetworkUsageSession {
    private typealias Pointer = UnsafeMutableRawPointer
    private typealias Counts = @convention(block) (CFDictionary?) -> Void
    private typealias Done = @convention(block) () -> Void

    private struct Functions {
        let create: @convention(c) (CFAllocator?, DispatchQueue, @escaping @convention(block) (Pointer?, Pointer?) -> Void) -> Pointer?
        let addTCP: @convention(c) (Pointer, UInt64, UInt64) -> Int32
        let addUDP: @convention(c) (Pointer, UInt64, UInt64) -> Int32
        let onDescription: @convention(c) (Pointer, @escaping Counts) -> Void
        let describe: @convention(c) (Pointer) -> Void
        let onCounts: @convention(c) (Pointer, @escaping Counts) -> Void
        let onRemoved: @convention(c) (Pointer, @escaping Done) -> Void
        let query: @convention(c) (Pointer, @escaping Done) -> Void
        let destroy: @convention(c) (Pointer) -> Void

        static let loaded: Functions? = {
            guard let library = dlopen("/System/Library/PrivateFrameworks/NetworkStatistics.framework/NetworkStatistics", RTLD_NOW) else { return nil }
            func find<T>(_ name: String, as type: T.Type) -> T? { dlsym(library, name).map { unsafeBitCast($0, to: type) } }
            guard let create = find("NStatManagerCreate", as: (@convention(c) (CFAllocator?, DispatchQueue, @escaping @convention(block) (Pointer?, Pointer?) -> Void) -> Pointer?).self),
                  let addTCP = find("NStatManagerAddAllTCPWithFilter", as: (@convention(c) (Pointer, UInt64, UInt64) -> Int32).self),
                  let addUDP = find("NStatManagerAddAllUDPWithFilter", as: (@convention(c) (Pointer, UInt64, UInt64) -> Int32).self),
                  let onDescription = find("NStatSourceSetDescriptionBlock", as: (@convention(c) (Pointer, @escaping Counts) -> Void).self),
                  let describe = find("NStatSourceQueryDescription", as: (@convention(c) (Pointer) -> Void).self),
                  let onCounts = find("NStatSourceSetCountsBlock", as: (@convention(c) (Pointer, @escaping Counts) -> Void).self),
                  let onRemoved = find("NStatSourceSetRemovedBlock", as: (@convention(c) (Pointer, @escaping Done) -> Void).self),
                  let query = find("NStatManagerQueryAllSources", as: (@convention(c) (Pointer, @escaping Done) -> Void).self),
                  let destroy = find("NStatManagerDestroy", as: (@convention(c) (Pointer) -> Void).self) else { return nil }
            return Functions(create: create, addTCP: addTCP, addUDP: addUDP, onDescription: onDescription, describe: describe, onCounts: onCounts, onRemoved: onRemoved, query: query, destroy: destroy)
        }()
    }

    private let functions: Functions
    private let queue = DispatchQueue(label: "com.tastyjam.glimpse.network-usage", qos: .utility)
    private let started = mach_absolute_time()
    private var manager: Pointer?
    // Both only touched on `queue`.
    private var totals: [Pointer: UInt64] = [:]
    private var pending: [pid_t: UInt64] = [:]

    init?() {
        guard let functions = Functions.loaded else { return nil }
        self.functions = functions
        manager = functions.create(kCFAllocatorDefault, queue) { [weak self] source, _ in
            guard let self, let source else { return }
            self.totals[source] = nil
            self.functions.onCounts(source) { [weak self] in self?.record($0, of: source) }
            self.functions.onRemoved(source) { [weak self] in self?.totals[source] = nil }
            // Counts name their process and interface only once the description has been asked for.
            self.functions.onDescription(source) { _ in }
            self.functions.describe(source)
        }
        guard let manager else { return nil }
        // The results aren't documented and aren't zero on success, so they say nothing useful.
        _ = functions.addTCP(manager, 0, 0)
        _ = functions.addUDP(manager, 0, 0)
    }

    deinit { if let manager { functions.destroy(manager) } }

    private func record(_ counts: CFDictionary?, of source: Pointer) {
        guard let counts = counts as? [String: Any] else { return }
        func number(_ key: String) -> UInt64? { (counts[key] as? NSNumber)?.uint64Value }
        let total = (number("rxBytes") ?? 0) &+ (number("txBytes") ?? 0)
        // A connection older than this session starts from what it has already moved.
        let isNew = (number("startAbsoluteTime") ?? 0) > started
        let previous = totals[source] ?? (isNew ? 0 : total)
        // `epid` is the app a system service is working for, such as the owner of a background
        // download; 0 when there is none. Without an owner yet, the bytes wait for the next reading.
        guard let pid = [number("epid"), number("processID")].compactMap({ $0 }).first(where: { $0 > 0 }) else {
            totals[source] = previous
            return
        }
        totals[source] = total
        // Traffic that never leaves the Mac isn't bandwidth.
        guard number("ifLoopback") != 1 else { return }
        if total > previous { pending[pid_t(truncatingIfNeeded: pid), default: 0] += total - previous }
    }

    func bytesSinceLastRead() -> [pid_t: UInt64] {
        guard let manager else { return [:] }
        let done = DispatchSemaphore(value: 0)
        functions.query(manager) { done.signal() }
        // Normally about 10 ms. Late counts are included in the next reading.
        _ = done.wait(timeout: .now() + 0.25)
        return queue.sync {
            defer { pending = [:] }
            return pending
        }
    }
}
#endif
