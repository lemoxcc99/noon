// SPDX-License-Identifier: GPL-3.0-or-later

import Testing
@testable import NoonCore

struct SystemMonitorTests {
    @Test("The first CPU reading establishes a baseline. Busy time includes nice and wraps per counter.")
    func load() {
        let initial = CPUTicks(user: .max - 4, system: 80, idle: 90, nice: 0)
        let end = CPUTicks(user: 5, system: 88, idle: 170, nice: 2)
        #expect(initial.usage(since: nil) == nil)
        #expect(initial.usage(since: initial) == nil)
        #expect(end.usage(since: initial) == 0.2)
    }

    @Test("Free and purgeable memory are not counted twice, compressed pages count at their physical size")
    func memory() throws {
        let page: UInt32 = 16_384
        let usage = try #require(MemoryUsage(anonymous: 200, purgeable: 25, wired: 30, compressed: 45,
                                             pageSize: page, total: 500 * UInt64(page)))
        #expect(usage.used == 250 * UInt64(page))
        #expect(usage.fraction == 0.5)
        #expect(MemoryUsage(used: 0, total: 0) == nil)
        #expect(MemoryUsage(used: 501, total: 500) == nil)
        #expect(MemoryUsage(anonymous: 5, purgeable: 6, wired: 1, compressed: 1, pageSize: 1, total: 8) == nil)
        #expect(MemoryUsage(anonymous: .max, purgeable: 0, wired: .max, compressed: .max,
                            pageSize: .max, total: .max) == nil)
    }

    @Test("The kernel pressure level is independent of memory usage")
    func pressure() {
        #expect(MemoryPressure(level: 1) == .normal)
        #expect(MemoryPressure(level: 2) == .warning)
        #expect(MemoryPressure(level: 4) == .critical)
        #expect(MemoryPressure(level: 0) == .unknown)
        #expect(MemoryPressure(level: 9) == .unknown)
    }

    @Test("Invalid telemetry is absent, while an idle GPU and saturated CPU are real samples")
    func missing() {
        let invalid = SystemSample(uptime: 1, cpu: .nan, gpu: 1.1, cpuTemperature: nil,
                                   gpuTemperature: nil, memory: nil, pressure: .unknown)
        #expect(invalid.cpu == nil && invalid.gpu == nil)
        let valid = SystemSample(uptime: 2, cpu: 1, gpu: 0, cpuTemperature: nil, gpuTemperature: nil,
                                 memory: MemoryUsage(used: 99, total: 100), pressure: .normal)
        #expect(valid.cpu == 1 && valid.gpu == 0 && valid.pressure == .normal)
    }

    @Test("Only known chip families have temperature keys and CPU and GPU groups stay separate")
    func sensors() {
        for chip in ["M1 Max", "M2", "M3 Pro", "M4 Max", "M5", "M6"] {
            let map = ChipSensorMap(brand: "Apple " + chip)
            #expect(!map.cpu.isEmpty && !map.gpu.isEmpty)
            #expect(Set(map.cpu).isDisjoint(with: map.gpu))
            #expect((map.cpu + map.gpu).allSatisfy { $0.utf8.count == 4 })
        }
        #expect(ChipSensorMap(brand: "Apple M3").gpu.contains("Tf14"))
        #expect(ChipSensorMap(brand: "Apple M4 Pro").cpu.contains("Tpx0"))
        let unknown = ChipSensorMap(brand: "Apple M100")
        #expect(unknown.cpu.isEmpty && unknown.gpu.isEmpty)
    }

    @Test("A transient sensor miss is tolerated but stale temperatures expire or reset on resumption")
    func temperature() {
        var reading = RecentTemperature()
        reading.update(61, restarting: true)
        for _ in 0..<2 { reading.update(nil, restarting: false) }
        #expect(reading.value == 61)
        reading.update(nil, restarting: false)
        #expect(reading.value == nil)
        reading.update(57.5, restarting: false)
        #expect(reading.value == 57.5)
        reading.update(nil, restarting: true)
        #expect(reading.value == nil)
    }
}
