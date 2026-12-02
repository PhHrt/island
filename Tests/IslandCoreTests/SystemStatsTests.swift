import Foundation
import Testing
@testable import IslandCore

@Suite("Processeur, mémoire, réseau")
struct SystemStatsTests {
    let t0 = Date(timeIntervalSinceReferenceDate: 1_000)

    func sample(user: UInt64, idle: UInt64, rx: UInt64 = 0, tx: UInt64 = 0, at: Date) -> SystemStats.Sample {
        SystemStats.Sample(user: user, system: 0, nice: 0, idle: idle, received: rx, sent: tx, at: at)
    }

    @Test func cpuLoadBetweenTwoSamples() {
        let a = sample(user: 100, idle: 900, at: t0)
        let b = sample(user: 130, idle: 970, at: t0.addingTimeInterval(1))
        #expect(SystemStats.cpu(from: a, to: b) == 0.3)
        #expect(SystemStats.cpu(from: a, to: a) == 0)
    }

    @Test func networkRates() {
        let a = sample(user: 0, idle: 0, rx: 1_000, tx: 500, at: t0)
        let b = sample(user: 0, idle: 0, rx: 3_000, tx: 1_500, at: t0.addingTimeInterval(2))
        let r = SystemStats.network(from: a, to: b)
        #expect(r.download == 1_000)
        #expect(r.upload == 500)
        // Compteur remis à zéro : pas de débit absurde.
        let reset = sample(user: 0, idle: 0, rx: 10, tx: 10, at: t0.addingTimeInterval(4))
        #expect(SystemStats.network(from: b, to: reset).download == 0)
    }

    @Test func memoryShare() {
        let gb: UInt64 = 1 << 30
        let page: UInt64 = 16_384
        let half = SystemStats.memory(appPages: (4 * gb) / page, wiredPages: (2 * gb) / page,
                                      compressedPages: (2 * gb) / page, pageSize: page, physical: 16 * gb)
        #expect(half == 0.5)
        #expect(SystemStats.memory(appPages: 1, wiredPages: 0, compressedPages: 0, pageSize: 1, physical: 0) == 0)
    }

    @Test func memoryPressureLevels() {
        #expect(SystemStats.MemoryPressure(level: 1) == .normal)
        #expect(SystemStats.MemoryPressure(level: 2) == .warning)
        #expect(SystemStats.MemoryPressure(level: 4) == .critical)
        #expect(SystemStats.MemoryPressure(level: 0) == .normal)
    }

    @Test func rateLabels() {
        let fr = Locale(identifier: "fr_FR")
        #expect(SystemStats.rateLabel(1_240_000, locale: Locale(identifier: "en_US")) == "1.2 MB/s")
        #expect(SystemStats.rateLabel(0, locale: fr) == "0 o/s")
        #expect(SystemStats.rateLabel(840_000, locale: fr) == "840 Ko/s")
        #expect(SystemStats.rateLabel(1_240_000, locale: fr) == "1,2 Mo/s")
        #expect(SystemStats.rateLabel(12_400_000, locale: fr) == "12 Mo/s")
    }
}
