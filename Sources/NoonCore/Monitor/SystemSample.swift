// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// A system-wide reading. Both plot time and uptime use the continuous boot clock.
public struct SystemSample: Sendable {
    public let uptime: TimeInterval
    public let cpu: Double?
    public let gpu: Double?
    public let cpuTemperature: Double?
    public let gpuTemperature: Double?
    public let memory: MemoryUsage?
    public let pressure: MemoryPressure

    public init(uptime: TimeInterval, cpu: Double?, gpu: Double?, cpuTemperature: Double?,
                gpuTemperature: Double?, memory: MemoryUsage?, pressure: MemoryPressure) {
        self.uptime = uptime
        self.cpu = cpu.flatMap { (0...1).contains($0) ? $0 : nil }
        self.gpu = gpu.flatMap { (0...1).contains($0) ? $0 : nil }
        self.cpuTemperature = cpuTemperature
        self.gpuTemperature = gpuTemperature
        self.memory = memory
        self.pressure = pressure
    }
}

public enum MemoryPressure: Sendable {
    case normal, warning, critical, unknown

    init(level: Int32) {
        switch level {
        case 1: self = .normal
        case 2: self = .warning
        case 4: self = .critical
        default: self = .unknown
        }
    }
}

public struct MemoryUsage: Sendable, Equatable {
    public let used: UInt64
    public let total: UInt64
    public var fraction: Double { Double(used) / Double(total) }

    public init?(used: UInt64, total: UInt64) {
        guard total > 0, used <= total else { return nil }
        self.used = used
        self.total = total
    }

    /// Anonymous memory excluding reclaimable pages, plus wired and physical compressor storage.
    init?(anonymous: UInt32, purgeable: UInt32, wired: UInt32, compressed: UInt32,
          pageSize: UInt32, total: UInt64) {
        guard pageSize > 0, anonymous >= purgeable else { return nil }
        let pages = UInt64(anonymous - purgeable) + UInt64(wired) + UInt64(compressed)
        guard pages <= total / UInt64(pageSize) else { return nil }
        self.init(used: pages * UInt64(pageSize), total: total)
    }
}

struct CPUTicks {
    let user, system, idle, nice: UInt32

    func usage(since old: Self?) -> Double? {
        guard let old else { return nil }
        // Each Mach counter can wrap independently on a long-running Mac.
        let busy = UInt64(user &- old.user) + UInt64(system &- old.system) + UInt64(nice &- old.nice)
        let total = busy + UInt64(idle &- old.idle)
        return total > 0 ? Double(busy) / Double(total) : nil
    }
}
