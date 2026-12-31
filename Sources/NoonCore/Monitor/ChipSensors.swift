// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation
import IOKit

/// Explicit Apple Silicon sensor allowlist. The same identifier can be reused
/// for a different part on a different chip. Unknown families get no estimate.
/// Hardware mappings: exelban/stats (Modules/Sensors/values.swift) and
/// vorssaint/vorssaint-utils (Services/Metrics/TemperatureSensorSelector.swift).
struct ChipSensorMap {
    let cpu: [String]
    let gpu: [String]

    init(brand: String) {
        let family = brand.split(separator: " ").dropFirst().first
        let cpuNames: String
        let gpuNames: String
        switch family {
        case "M1":
            cpuNames = "Tp01 Tp05 Tp09 Tp0D Tp0H Tp0L Tp0P Tp0T Tp0X Tp0b Tp2a Tp3a Tp4a Tp5a Tp7a Tp8a Tp9a Te0a Te3a"
            gpuNames = "Tg05 Tg0D Tg0L Tg0T Tg0a Tg0b Tg0c Tg0d"
        case "M2":
            cpuNames = "Tp01 Tp05 Tp09 Tp0D Tp0X Tp0b Tp0f Tp0j Tp1h Tp1l Tp1p Tp1t"
            gpuNames = "Tg0f Tg0j"
        case "M3":
            cpuNames = "Te05 Te0L Te0P Te0S Tf04 Tf09 Tf0A Tf0B Tf0D Tf0E Tf44 Tf49 Tf4A Tf4B Tf4D Tf4E"
            gpuNames = "Tf14 Tf18 Tf19 Tf1A Tf24 Tf28 Tf29 Tf2A"
        case "M4":
            cpuNames = brand == "Apple M4 Pro" || brand == "Apple M4 Max"
                ? "Tex0 Tex1 Tex2 Tex3 Tpx0 Tpx1 Tpx2 Tpx3 Tpx4 Tpx5 Tpx8 Tpx9 TpxA TpxB TpxC TpxD"
                : "Te05 Te0S Te09 Te0H Tp01 Tp05 Tp09 Tp0D Tp0V Tp0Y Tp0b Tp0e"
            gpuNames = "Tg0G Tg0H Tg1U Tg1k Tg0K Tg0L Tg0d Tg0e Tg0j Tg0k"
        case "M5":
            cpuNames = "Tp00 Tp04 Tp08 Tp0C Tp0G Tp0K Tp0O Tp0R Tp0U Tp0X Tp0a Tp0d Tp0g Tp0j Tp0m Tp0p Tp0u Tp0y"
            gpuNames = "Tg0U Tg0X Tg0d Tg0g Tg0j Tg1Y Tg1c Tg1g"
        case "M6":
            cpuNames = "Tp0j Tp0g Tp09 Tp07 Tp0m Tp0L Tp0I Tp0d Tp0E Tp0G Tp0b Tp05 Te07 Te08 Te09 Te0c Te0h Te0i"
            gpuNames = "Tg1e Tg0d Tg0c Tg0b Tg1c Tg1d Tg07 Tg1f Tg09 Tg0a Tg1g Tg1h"
        default:
            cpuNames = ""
            gpuNames = ""
        }
        cpu = cpuNames.split(separator: " ").map(String.init)
        gpu = gpuNames.split(separator: " ").map(String.init)
    }
}

struct ChipSensors {
    private var keys: (cpu: [Sensor], gpu: [Sensor])?

    mutating func read() -> (cpu: Double?, gpu: Double?) {
        if let keys, keys.cpu.isEmpty && keys.gpu.isEmpty { return (nil, nil) }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return (nil, nil) }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return (nil, nil) }
        defer { IOServiceClose(connection) }

        if keys == nil {
            var bytes = [UInt8](repeating: 0, count: 128)
            var length = bytes.count
            guard sysctlbyname("machdep.cpu.brand_string", &bytes, &length, nil, 0) == 0 else { return (nil, nil) }
            let brand = String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
            let map = ChipSensorMap(brand: brand)
            keys = (map.cpu.compactMap { Sensor($0, connection) }, map.gpu.compactMap { Sensor($0, connection) })
        }
        func hottest(_ group: [Sensor]) -> Double? {
            group.compactMap { $0.read(connection) }.max()
        }
        guard let keys else { return (nil, nil) }
        return (hottest(keys.cpu), hottest(keys.gpu))
    }

    private struct Sensor {
        let code: UInt32
        let size: UInt32

        init?(_ name: String, _ connection: io_connect_t) {
            code = name.utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            guard let info = query(.info, code: code, connection: connection) else { return nil }
            switch (info.size, info.type) {
            case (4, 0x666c7420), (2, 0x73703738): size = info.size // flt␠ and sp78
            default: return nil
            }
        }

        func read(_ connection: io_connect_t) -> Double? {
            guard let response = query(.read, code: code, size: size, connection: connection) else { return nil }
            let value: Double
            if size == 4 {
                value = Double(Float(bitPattern: response.firstBytes))
            } else {
                value = Double(Int16(bigEndian: Int16(truncatingIfNeeded: response.firstBytes))) / 256
            }
            return (10..<125).contains(value) ? value : nil
        }
    }

    // Read-only AppleSMC user-client messages. Preserve the fixed 80-byte ABI
    // and fail closed if the layout, reply length or controller status changes.
    private enum Request: UInt8 { case read = 5, info = 9 }

    private struct Message {
        var key: UInt32
        var reserved: (UInt32, UInt32, UInt32, UInt32, UInt32, UInt32) = (0, 0, 0, 0, 0, 0)
        var size: UInt32
        var type: UInt32 = 0
        var attributes: UInt32 = 0
        var result: UInt8 = 0
        var status: UInt8 = 0
        var command: UInt8
        var padding: UInt8 = 0
        var index: UInt32 = 0
        var firstBytes: UInt32 = 0
        var tail: (UInt32, UInt32, UInt32, UInt32, UInt32, UInt32, UInt32) = (0, 0, 0, 0, 0, 0, 0)
    }

    private static func query(_ request: Request, code: UInt32, size: UInt32 = 0,
                              connection: io_connect_t) -> Message? {
        let length = MemoryLayout<Message>.size
        guard length == 80 else { return nil }
        var input = Message(key: code, size: size, command: request.rawValue)
        var output = Message(key: 0, size: 0, command: 0)
        var actual = length
        let result = IOConnectCallStructMethod(connection, 2, &input, length, &output, &actual)
        guard result == KERN_SUCCESS, actual == length, output.result == 0 else { return nil }
        return output
    }
}
