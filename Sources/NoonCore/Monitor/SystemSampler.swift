// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation
import IOKit

/// Serializes the Mach and IOKit reads away from AppKit. No timers or open
/// device handles are owned by the sampler, so it can sit idle between visits.
public actor SystemSampler {
    private var previous: (time: TimeInterval, ticks: CPUTicks)?
    private var sensors = ChipSensors()
    private var lastThermalRead = -TimeInterval.infinity
    private var cpuTemperature = RecentTemperature()
    private var gpuTemperature = RecentTemperature()
    private let physicalMemory = ProcessInfo.processInfo.physicalMemory

    public init() {}

    public func sample(restarting: Bool) -> SystemSample {
        let now = TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ticks = Self.cpuTicks(host)
        let interrupted = restarting || previous.map { now - $0.time > 2.5 } == true
        let usage = interrupted ? nil : ticks?.usage(since: previous?.ticks)
        previous = ticks.map { (now, $0) }

        if interrupted || now - lastThermalRead >= 1.95 {
            if interrupted { sensors = ChipSensors() }
            let temperatures = sensors.read()
            lastThermalRead = now
            cpuTemperature.update(temperatures.cpu, restarting: interrupted)
            gpuTemperature.update(temperatures.gpu, restarting: interrupted)
        }

        return SystemSample(
            uptime: now, cpu: usage, gpu: Self.gpuLoad(),
            cpuTemperature: cpuTemperature.value, gpuTemperature: gpuTemperature.value,
            memory: Self.memory(host, total: physicalMemory), pressure: Self.pressure()
        )
    }

    private static func cpuTicks(_ host: host_t) -> CPUTicks? {
        var info = host_cpu_load_info()
        var words = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(words)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &words)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let ticks = info.cpu_ticks
        return CPUTicks(user: ticks.0, system: ticks.1, idle: ticks.2, nice: ticks.3)
    }

    private static func gpuLoad() -> Double? {
        // This driver property isn't guaranteed on every OS/device. A missing key
        // must not produce a misleading 0% reading.
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"),
                                           &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        while case let device = IOIteratorNext(iterator), device != 0 {
            defer { IOObjectRelease(device) }
            let property = IORegistryEntryCreateCFProperty(device, "PerformanceStatistics" as CFString, nil, 0)
            if let stats = property?.takeRetainedValue() as? [String: Any],
               let percent = stats["Device Utilization %"] as? NSNumber,
               (0...100).contains(percent.doubleValue) {
                return percent.doubleValue / 100
            }
        }
        return nil
    }

    private static func memory(_ host: host_t, total: UInt64) -> MemoryUsage? {
        var pageSize: vm_size_t = 0
        guard host_page_size(host, &pageSize) == KERN_SUCCESS,
              let bytes = UInt32(exactly: pageSize) else { return nil }
        var vm = vm_statistics64()
        var words = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &vm) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(words)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &words)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return MemoryUsage(anonymous: vm.internal_page_count, purgeable: vm.purgeable_count,
                           wired: vm.wire_count, compressed: vm.compressor_page_count,
                           pageSize: bytes, total: total)
    }

    private static func pressure() -> MemoryPressure {
        var level: Int32 = 0
        var bytes = MemoryLayout.size(ofValue: level)
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &bytes, nil, 0) == 0,
              bytes == MemoryLayout<Int32>.size else { return .unknown }
        return MemoryPressure(level: level)
    }
}

struct RecentTemperature {
    private(set) var value: Double?
    private var misses = 0

    mutating func update(_ reading: Double?, restarting: Bool) {
        misses = reading == nil ? misses + 1 : 0
        if restarting || reading != nil || misses >= 3 { value = reading }
    }
}
