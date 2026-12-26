// SPDX-License-Identifier: GPL-3.0-or-later

import CoreAudio
import Synchronization
import Testing
@testable import NoonCore

private final class AudioFixture: AudioProperties {
    struct State: Sendable {
        var output: UInt32 = 100
        var otherOutput: UInt32?
        var otherAlive: UInt32 = 1
        var otherMask: UInt32? = 3
        var otherTransport: UInt32 = kAudioDeviceTransportTypeBluetooth
        var transport: UInt32 = kAudioDeviceTransportTypeBluetooth
        var alive: UInt32 = 1
        var apple: UInt32? = 1
        var name: String? = "AirPods Pro"
        var mask: UInt32? = 3
        var mode: UInt32? = 2
        var writable = true
        var reject = false
        var switchBeforeWrite = false
        var changeOutputOnWrite = false
        var disconnectOnWrite = false
        var readbacks: [UInt32] = []
        var writes: [UInt32] = []
    }

    let state = Mutex(State())

    func outputDevices() -> [AudioDeviceID] {
        state.withLock { data in [data.output, data.otherOutput].compactMap { $0 } }
    }

    func integer(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) throws(ListeningError) -> UInt32? {
        state.withLock { data in
            if object == data.otherOutput {
                switch selector {
                case kAudioDevicePropertyTransportType: return data.otherTransport
                case kAudioDevicePropertyDeviceIsAlive: return data.otherAlive
                case 0x6961_6170: return 1
                case 0x6C73_6D73: return data.otherMask
                case 0x6C73_746D: return 0
                default: return nil
                }
            }
            switch selector {
            case kAudioHardwarePropertyDefaultOutputDevice:
                return data.output
            case kAudioDevicePropertyTransportType: return data.transport
            case kAudioDevicePropertyDeviceIsAlive: return data.alive
            case 0x6961_6170: return data.apple
            case 0x6C73_6D73: return data.mask
            case 0x6C73_746D:
                if !data.writes.isEmpty, !data.readbacks.isEmpty { data.mode = data.readbacks.removeFirst() }
                return data.mode
            default: return nil
            }
        }
    }

    func name(_ object: AudioObjectID) -> String? { state.withLock { $0.name } }

    func writable(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
        state.withLock { data in
            if data.switchBeforeWrite { data.output += 1 }
            return data.writable && selector == 0x6C73_746D
        }
    }

    func set(_ value: UInt32, on object: AudioObjectID, _ selector: AudioObjectPropertySelector) throws(ListeningError) {
        let accepted = state.withLock { data in
            guard selector == 0x6C73_746D, object == data.output else { return false }
            data.writes.append(value)
            if data.changeOutputOnWrite { data.output += 1 }
            if data.disconnectOnWrite { data.alive = 0 }
            if !data.reject { data.mode = value }
            return !data.reject
        }
        if !accepted { throw .writeFailed }
    }

    var hardware: CoreAudioHeadphones { CoreAudioHeadphones(properties: self) }
    var control: ListeningControl { ListeningControl(hardware: hardware, interval: .zero) }
    var writes: [UInt32] { state.withLock { $0.writes } }
}

@Suite("Headphone listening modes")
struct ListeningControlTests {
    @Test("Toggle reads the live mode and writes to the same output only")
    func toggle() async throws {
        let audio = AudioFixture()
        let first = try await audio.control.perform(.toggle)
        #expect(first.mode == .transparency)
        let second = try await audio.control.perform(.toggle)
        #expect(second.mode == .noiseCancellation)
        audio.state.withLock { $0.mode = 4 }
        let adaptive = try await audio.control.perform(.toggle)
        #expect(adaptive.mode == .noiseCancellation)
        audio.state.withLock { $0.mode = 1 }
        let off = try await audio.control.perform(.toggle)
        #expect(off.mode == .noiseCancellation)
        #expect(audio.writes == [3, 2, 2, 2])
    }

    @Test("Explicit modes are idempotent and never write Off or Adaptive")
    func direct() async throws {
        let audio = AudioFixture()
        _ = try await audio.control.perform(.noiseCancellation, expecting: 100)
        #expect(audio.writes.isEmpty)
        _ = try await audio.control.perform(.transparency)
        _ = try await audio.control.perform(.transparency)
        _ = try await audio.control.perform(.noiseCancellation)
        #expect(throws: ListeningError.unsupported) { try audio.hardware.write(.off, to: 100) }
        #expect(throws: ListeningError.unsupported) { try audio.hardware.write(.adaptive, to: 100) }
        #expect(audio.writes == [3, 2])
    }

    @Test("Distinguish an available but unselected output from missing, offline or incompatible headphones")
    func inactiveOutput() async throws {
        let audio = AudioFixture()
        audio.state.withLock { $0.transport = kAudioDeviceTransportTypeBuiltIn }
        #expect(throws: ListeningError.selectHeadphones) { try audio.hardware.read() }
        audio.state.withLock { $0.otherOutput = 200 }
        #expect(audio.hardware.bluetoothOutputIDs() == [200])
        for command in ListeningCommand.allCases {
            await #expect(throws: ListeningError.selectOutput) { try await audio.control.perform(command) }
        }
        audio.state.withLock { $0.otherAlive = 0 }
        #expect(throws: ListeningError.selectHeadphones) { try audio.hardware.read() }
        audio.state.withLock { $0.otherAlive = 1; $0.otherMask = nil }
        #expect(throws: ListeningError.selectHeadphones) { try audio.hardware.read() }
        audio.state.withLock { $0.otherMask = 3; $0.otherTransport = kAudioDeviceTransportTypeVirtual }
        #expect(audio.hardware.bluetoothOutputIDs().isEmpty)
        #expect(throws: ListeningError.selectHeadphones) { try audio.hardware.read() }
        audio.state.withLock { $0.otherTransport = kAudioDeviceTransportTypeBluetoothLE }
        #expect(throws: ListeningError.selectOutput) { try audio.hardware.read() }
        audio.state.withLock { $0.transport = kAudioDeviceTransportTypeBluetooth }
        let chosen = try audio.hardware.read()
        #expect(chosen.id == 100)
        #expect(audio.writes.isEmpty)
    }

    @Test("Headphones use the driver's mode capabilities even when the Apple flag is zero or absent")
    func independentOfBrand() async throws {
        let audio = AudioFixture()
        audio.state.withLock {
            $0.name = "Studio Headphones"
            $0.apple = 0
        }
        let result = try await audio.control.perform(.toggle)
        #expect(result.name == "Studio Headphones")
        #expect(result.mode == .transparency)
        audio.state.withLock {
            $0.transport = kAudioDeviceTransportTypeBluetoothLE
            $0.apple = nil
            $0.name = nil
        }
        let anonymous = try await audio.control.perform(.toggle)
        #expect(anonymous.name.isEmpty)
        #expect(anonymous.mode == .noiseCancellation)
        audio.state.withLock {
            $0.name = "AirPods Pro"
            $0.apple = 1
            $0.mask = nil
        }
        await #expect(throws: ListeningError.unsupported) { try await audio.control.perform(.toggle) }
        #expect(audio.writes == [3, 2])
    }

    @Test("A speaker, missing device, or unrelated Bluetooth endpoint is never written")
    func wrongOutput() async {
        let audio = AudioFixture()
        audio.state.withLock { $0.transport = kAudioDeviceTransportTypeBuiltIn }
        await #expect(throws: ListeningError.selectHeadphones) { try await audio.control.perform(.toggle) }
        audio.state.withLock { $0.transport = kAudioDeviceTransportTypeBluetooth; $0.mask = nil }
        await #expect(throws: ListeningError.unsupported) { try await audio.control.perform(.toggle) }
        audio.state.withLock { $0.mask = 3; $0.alive = 0 }
        await #expect(throws: ListeningError.selectHeadphones) { try await audio.control.perform(.toggle) }
        audio.state.withLock { $0.output = 0 }
        await #expect(throws: ListeningError.selectHeadphones) { try await audio.control.perform(.toggle) }
        #expect(audio.writes.isEmpty)
    }

    @Test("Losing and restoring an unselected headset changes the guidance even with no default output")
    func alternateAvailability() async {
        let audio = AudioFixture()
        audio.state.withLock {
            $0.output = kAudioObjectUnknown
            $0.otherOutput = 200
            $0.otherTransport = kAudioDeviceTransportTypeBluetoothLE
        }
        await #expect(throws: ListeningError.selectOutput) { try await audio.control.perform(.toggle) }
        audio.state.withLock { $0.otherAlive = 0 }
        await #expect(throws: ListeningError.selectHeadphones) { try await audio.control.perform(.toggle) }
        #expect(audio.hardware.bluetoothOutputIDs() == [200])
        audio.state.withLock { $0.otherAlive = 1 }
        await #expect(throws: ListeningError.selectOutput) { try await audio.control.perform(.toggle) }
        #expect(audio.writes.isEmpty)
    }

    @Test("Capabilities, known raw values and writability gate every command")
    func capabilities() async throws {
        let audio = AudioFixture()
        audio.state.withLock { $0.mask = nil }
        await #expect(throws: ListeningError.unsupported) { try await audio.control.perform(.toggle) }
        audio.state.withLock { $0.mask = 0x81 }
        await #expect(throws: ListeningError.unsupported) { try await audio.control.perform(.toggle) }
        await #expect(throws: ListeningError.unsupported) { try await audio.control.perform(.transparency) }
        audio.state.withLock { $0.mask = 2 }
        await #expect(throws: ListeningError.unsupported) { try await audio.control.perform(.noiseCancellation) }
        audio.state.withLock { $0.mask = 7; $0.mode = 19 }
        await #expect(throws: ListeningError.unreadable) { try await audio.control.perform(.toggle) }
        audio.state.withLock { $0.mode = 0 }
        await #expect(throws: ListeningError.unreadable) { try await audio.control.perform(.toggle) }
        audio.state.withLock { $0.mode = 2; $0.writable = false }
        await #expect(throws: ListeningError.readOnly) { try await audio.control.perform(.toggle) }
        #expect(audio.writes.isEmpty)
        audio.state.withLock { $0.writable = true; $0.apple = nil; $0.mask = 0x83 }
        _ = try await audio.control.perform(.toggle)
        #expect(audio.writes == [3])
    }

    @Test("A stale panel or a route switch between reading and writing cannot target new headphones")
    func outputChanged() async {
        let audio = AudioFixture()
        await #expect(throws: ListeningError.outputChanged) { try await audio.control.perform(.toggle, expecting: 90) }
        audio.state.withLock { $0.switchBeforeWrite = true }
        await #expect(throws: ListeningError.outputChanged) { try await audio.control.perform(.toggle) }
        #expect(audio.writes.isEmpty)
    }

    @Test("A setter failure, disconnect or changed output never yields a success or second write")
    func failedWrite() async {
        let audio = AudioFixture()
        audio.state.withLock { $0.reject = true }
        await #expect(throws: ListeningError.writeFailed) { try await audio.control.perform(.toggle) }
        audio.state.withLock { $0.reject = false; $0.changeOutputOnWrite = true }
        await #expect(throws: ListeningError.outputChanged) { try await audio.control.perform(.toggle) }
        audio.state.withLock { $0.changeOutputOnWrite = false; $0.disconnectOnWrite = true }
        await #expect(throws: ListeningError.selectHeadphones) { try await audio.control.perform(.toggle) }
        #expect(audio.writes == [3, 3, 2])
    }

    @Test("Tolerate lag and reject a transient cache echo")
    func readback() async throws {
        let audio = AudioFixture()
        audio.state.withLock { $0.readbacks = [3, 2] }
        await #expect(throws: ListeningError.unconfirmed) { try await audio.control.perform(.toggle) }
        let lagging = AudioFixture()
        lagging.state.withLock { $0.readbacks = [2, 2, 3, 3] }
        let device = try await lagging.control.perform(.toggle)
        #expect(device.mode == .transparency)
        #expect(lagging.writes == [3])
    }

    @Test("A headset can report the requested mode for half a second before reverting")
    func delayedRollback() async throws {
        let audio = AudioFixture()
        audio.state.withLock {
            $0.mode = 3
            $0.readbacks = [2, 2, 2, 2, 2, 2, 3]
        }
        await #expect(throws: ListeningError.unconfirmed) { try await audio.control.perform(.toggle) }
        #expect(audio.writes == [2])
    }

    @Test("A late correction can settle without a second command")
    func lateRecovery() async throws {
        let audio = AudioFixture()
        audio.state.withLock {
            $0.mode = 3
            $0.readbacks = [2, 2, 2, 2, 2, 2, 3, 3, 3, 2, 2, 2]
        }
        let result = try await audio.control.perform(.toggle, expecting: 100)
        #expect(result.mode == .noiseCancellation)
        #expect(audio.state.withLock { $0.readbacks.isEmpty })
        #expect(audio.writes == [2])
    }

    @Test("Cancellation before execution produces no side effects")
    func cancel() async {
        let audio = AudioFixture()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await audio.control.perform(.toggle)
        }
        await #expect(throws: ListeningError.cancelled) { try await task.value }
        #expect(audio.writes.isEmpty)
    }
}
