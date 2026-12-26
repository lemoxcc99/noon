// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public enum ListeningMode: UInt32, Sendable {
    case off = 1
    case noiseCancellation = 2
    case transparency = 3
    case adaptive = 4
}

public enum ListeningCommand: String, CaseIterable, Identifiable, Sendable {
    case toggle
    case noiseCancellation
    case transparency

    public var id: String { rawValue }

    public func target(for device: ListeningDevice) throws(ListeningError) -> ListeningMode {
        guard device.isWritable else { throw .readOnly }
        let target: ListeningMode
        switch self {
        case .toggle:
            guard device.supportsNoiseCancellation && device.supportsTransparency else {
                throw .unsupported
            }
            target = device.mode == .noiseCancellation ? .transparency : .noiseCancellation
        case .noiseCancellation:
            guard device.supportsNoiseCancellation else { throw .unsupported }
            target = .noiseCancellation
        case .transparency:
            guard device.supportsTransparency else { throw .unsupported }
            target = .transparency
        }
        return target
    }
}

public struct ListeningDevice: Equatable, Sendable, Identifiable {
    public let id: UInt32
    public let name: String
    public let mode: ListeningMode
    public let supportsNoiseCancellation: Bool
    public let supportsTransparency: Bool
    public let isWritable: Bool

    public init(
        id: UInt32, name: String, mode: ListeningMode,
        supportsNoiseCancellation: Bool, supportsTransparency: Bool, isWritable: Bool
    ) {
        self.id = id
        self.name = name
        self.mode = mode
        self.supportsNoiseCancellation = supportsNoiseCancellation
        self.supportsTransparency = supportsTransparency
        self.isWritable = isWritable
    }
}

public enum ListeningError: Error, Equatable, Sendable {
    case selectHeadphones
    case selectOutput
    case unsupported
    case readOnly
    case unreadable
    case outputChanged
    case writeFailed
    case unconfirmed
    case cancelled
}

public protocol ListeningHardware: Sendable {
    func read() throws(ListeningError) -> ListeningDevice
    func write(_ mode: ListeningMode, to deviceID: UInt32) throws(ListeningError)
}

public struct ListeningControl: Sendable {
    private let hardware: any ListeningHardware
    private let interval: Duration

    public init(hardware: any ListeningHardware, interval: Duration = .milliseconds(80)) {
        self.hardware = hardware
        self.interval = interval
    }

    public func read() async -> Result<ListeningDevice, ListeningError> {
        do { return .success(try hardware.read()) }
        catch { return .failure(error) }
    }

    public func perform(
        _ command: ListeningCommand,
        expecting deviceID: UInt32? = nil
    ) async throws(ListeningError) -> ListeningDevice {
        guard !Task.isCancelled else { throw .cancelled }
        let device = try hardware.read()
        if let deviceID, deviceID != device.id { throw .outputChanged }
        let target = try command.target(for: device)
        guard target != device.mode else { return device }
        guard !Task.isCancelled else { throw .cancelled }
        try hardware.write(target, to: device.id)

        // HAL may echo the write for over 500 ms before the headset reports the previous mode.
        // Send only one command, and wait past that echo for a stable reading on the same output.
        let earliestConfirmation = 10
        let maximumSamples = 25
        var matches = 0
        for sample in 1...maximumSamples {
            do { try await Task.sleep(for: interval) }
            catch { throw .cancelled }
            guard !Task.isCancelled else { throw .cancelled }
            let observed = try hardware.read()
            guard observed.id == device.id else { throw .outputChanged }
            matches = observed.mode == target ? matches + 1 : 0
            if sample >= earliestConfirmation && matches >= 3 { return observed }
        }
        throw .unconfirmed
    }
}
