import CoreWLAN
import Darwin
import Foundation
import Network
import IslandCore
import Observation

/// Processeur, mémoire et réseau. Mesurés une fois par seconde, et seulement pendant que l'île est ouverte
/// avec ce bloc affiché : rien ne tourne le reste du temps.
@MainActor
final class SystemStatsProvider {
    private weak var model: IslandModel?
    private var timer: Timer?
    private var last: SystemStats.Sample?
    /// Chemin réseau courant (connecté ? par câble ?), suivi seulement pendant les mesures.
    private var pathMonitor: NWPathMonitor?
    private var path: (connected: Bool, wired: Bool) = (true, false)

    init(model: IslandModel) {
        self.model = model
    }

    func start() {
        follow()
    }

    /// Démarre ou arrête les mesures quand l'île s'ouvre ou se ferme.
    private func follow() {
        guard let model else { return }
        let wanted = withObservationTracking {
            model.mode == .expanded && model.isVisible(.systemStats)
        } onChange: { [weak self] in
            DispatchQueue.main.async { self?.follow() }
        }
        wanted ? startSampling() : stopSampling()
    }

    private func startSampling() {
        guard timer == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] p in
            let state = (p.status == .satisfied, p.usesInterfaceType(.wiredEthernet))
            DispatchQueue.main.async { self?.path = state }
        }
        monitor.start(queue: .global(qos: .utility))
        pathMonitor = monitor
        last = Self.sample()
        measure()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.measure() }
        }
        timer?.tolerance = 0.2
    }

    private func stopSampling() {
        timer?.invalidate()
        timer = nil
        last = nil
        pathMonitor?.cancel()
        pathMonitor = nil
    }

    private func measure() {
        guard let model, let now = Self.sample() else { return }
        var stats = model.systemStats ?? SystemStats()
        if let last {
            stats.cpu = SystemStats.cpu(from: last, to: now)
            let net = SystemStats.network(from: last, to: now)
            stats.download = net.download
            stats.upload = net.upload
        }
        stats.memory = Self.memoryUsed() ?? stats.memory
        stats.pressure = SystemStats.MemoryPressure(level: Self.pressureLevel())
        // Force du signal Wi-Fi : lisible sans autorisation (le nom du réseau, lui, n'est jamais lu).
        let rssi = CWWiFiClient.shared().interface()?.rssiValue() ?? 0
        stats.network = NetworkQuality(connected: path.connected, wired: path.wired, rssi: rssi)
        last = now
        if stats != model.systemStats { model.systemStats = stats }
    }

    // MARK: Lectures système

    private static func sample() -> SystemStats.Sample? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let t = info.cpu_ticks
        let (rx, tx) = networkBytes()
        return SystemStats.Sample(user: UInt64(t.0), system: UInt64(t.1), nice: UInt64(t.3), idle: UInt64(t.2),
                                  received: rx, sent: tx, at: Date())
    }

    /// Octets cumulés de toutes les interfaces actives, sauf la boucle locale.
    private static func networkBytes() -> (UInt64, UInt64) {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return (0, 0) }
        defer { freeifaddrs(head) }
        var rx: UInt64 = 0, tx: UInt64 = 0
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ifa = cursor {
            let flags = Int32(ifa.pointee.ifa_flags)
            if let addr = ifa.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
               flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0, let data = ifa.pointee.ifa_data {
                let d = data.assumingMemoryBound(to: if_data.self).pointee
                rx += UInt64(d.ifi_ibytes)
                tx += UInt64(d.ifi_obytes)
            }
            cursor = ifa.pointee.ifa_next
        }
        return (rx, tx)
    }

    private static func pressureLevel() -> Int {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return 1 }
        return Int(level)
    }

    private static func memoryUsed() -> Double? {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let app = UInt64(vm.internal_page_count) - min(UInt64(vm.internal_page_count), UInt64(vm.purgeable_count))
        return SystemStats.memory(appPages: app, wiredPages: UInt64(vm.wire_count),
                                  compressedPages: UInt64(vm.compressor_page_count),
                                  pageSize: UInt64(vm_kernel_page_size), physical: ProcessInfo.processInfo.physicalMemory)
    }
}
