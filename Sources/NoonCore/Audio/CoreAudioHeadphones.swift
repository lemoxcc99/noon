// SPDX-License-Identifier: GPL-3.0-or-later

import CoreAudio
import Foundation

protocol AudioProperties: Sendable {
    func outputDevices() -> [AudioDeviceID]
    func integer(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) throws(ListeningError) -> UInt32?
    func name(_ object: AudioObjectID) -> String?
    func writable(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool
    func set(_ value: UInt32, on object: AudioObjectID, _ selector: AudioObjectPropertySelector) throws(ListeningError)
}

public struct CoreAudioHeadphones: ListeningHardware {
    public static let modeSelector: AudioObjectPropertySelector = 0x6C73_746D
    public static let supportSelector: AudioObjectPropertySelector = 0x6C73_6D73
    private let properties: any AudioProperties

    public init() {
        properties = SystemAudioProperties()
    }

    init(properties: any AudioProperties) {
        self.properties = properties
    }

    public func outputID() throws(ListeningError) -> AudioDeviceID {
        guard let device = try properties.integer(
            AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice
        ), device != kAudioObjectUnknown else { throw .selectHeadphones }
        return device
    }

    // Keep inactive Bluetooth outputs observable while a speaker is selected.
    package func bluetoothOutputIDs() -> [AudioDeviceID] {
        properties.outputDevices().filter { id in
            id != kAudioObjectUnknown && (try? isBluetooth(id)) == true
        }
    }

    public func read() throws(ListeningError) -> ListeningDevice {
        var device = AudioDeviceID(kAudioObjectUnknown)
        let capabilities: (mask: UInt32, mode: UInt32)
        do {
            device = try outputID()
            capabilities = try listeningProperties(on: device)
        } catch {
            if error == .selectHeadphones || error == .unsupported {
                let available = properties.outputDevices().contains { other in
                    other != kAudioObjectUnknown && other != device && (try? listeningProperties(on: other)) != nil
                }
                if available { throw .selectOutput }
            }
            throw error
        }
        guard let mode = ListeningMode(rawValue: capabilities.mode) else { throw .unreadable }
        return ListeningDevice(
            id: device, name: properties.name(device) ?? "", mode: mode,
            supportsNoiseCancellation: capabilities.mask & 1 != 0,
            supportsTransparency: capabilities.mask & 2 != 0,
            isWritable: properties.writable(device, Self.modeSelector)
        )
    }

    private func isBluetooth(_ device: AudioDeviceID) throws(ListeningError) -> Bool {
        let transport = try properties.integer(device, kAudioDevicePropertyTransportType)
        return transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE
    }

    private func listeningProperties(on device: AudioDeviceID) throws(ListeningError) -> (mask: UInt32, mode: UInt32) {
        guard try isBluetooth(device) else { throw .selectHeadphones }
        guard try properties.integer(device, kAudioDevicePropertyDeviceIsAlive) == 1 else {
            throw .selectHeadphones
        }
        // The driver must expose listening controls. Neither a brand flag nor the device name is a capability.
        guard let mask = try properties.integer(device, Self.supportSelector), mask & 3 != 0,
              let rawMode = try properties.integer(device, Self.modeSelector) else { throw .unsupported }
        return (mask, rawMode)
    }

    public func write(_ mode: ListeningMode, to deviceID: UInt32) throws(ListeningError) {
        let current = try read()
        guard current.id == deviceID else { throw .outputChanged }
        switch mode {
        case .noiseCancellation:
            _ = try ListeningCommand.noiseCancellation.target(for: current)
        case .transparency:
            _ = try ListeningCommand.transparency.target(for: current)
        case .off, .adaptive:
            throw .unsupported
        }
        guard current.mode != mode else { return }
        guard try outputID() == deviceID else { throw .outputChanged }
        try properties.set(mode.rawValue, on: deviceID, Self.modeSelector)
    }
}

extension AudioObjectPropertyAddress {
    init(global selector: AudioObjectPropertySelector) {
        self.init(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    }
}

private struct SystemAudioProperties: AudioProperties {
    func outputDevices() -> [AudioDeviceID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = AudioObjectPropertyAddress(global: kAudioHardwarePropertyDevices)
        let stride = UInt32(MemoryLayout<AudioDeviceID>.stride)
        var bytes: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &bytes) == noErr,
              bytes > 0, bytes.isMultiple(of: stride) else { return [] }
        var devices = [AudioDeviceID](repeating: 0, count: Int(bytes / stride))
        let status = devices.withUnsafeMutableBytes { buffer in
            AudioObjectGetPropertyData(system, &list, 0, nil, &bytes, buffer.baseAddress!)
        }
        guard status == noErr, bytes.isMultiple(of: stride) else { return [] }
        var outputs = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        return devices.prefix(Int(bytes / stride)).filter { device in
            var streamBytes: UInt32 = 0
            return device != kAudioObjectUnknown &&
                AudioObjectGetPropertyDataSize(device, &outputs, 0, nil, &streamBytes) == noErr &&
                streamBytes >= MemoryLayout<AudioStreamID>.stride
        }
    }

    func integer(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) throws(ListeningError) -> UInt32? {
        var address = AudioObjectPropertyAddress(global: selector)
        guard AudioObjectHasProperty(object, &address) else { return nil }
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr,
              size == MemoryLayout<UInt32>.size else { throw .unreadable }
        var result: UInt32 = 0
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &result) == noErr,
              size == MemoryLayout<UInt32>.size else { throw .unreadable }
        return result
    }

    func name(_ object: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(global: kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: name))
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &name) == noErr,
              let value = name?.takeRetainedValue() else { return nil }
        return value as String
    }

    func writable(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
        var address = AudioObjectPropertyAddress(global: selector)
        var result = DarwinBoolean(false)
        return AudioObjectIsPropertySettable(object, &address, &result) == noErr && result.boolValue
    }

    func set(_ value: UInt32, on object: AudioObjectID, _ selector: AudioObjectPropertySelector) throws(ListeningError) {
        var address = AudioObjectPropertyAddress(global: selector)
        var data = value
        let size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectSetPropertyData(object, &address, 0, nil, size, &data) == noErr else {
            throw .writeFailed
        }
    }
}
