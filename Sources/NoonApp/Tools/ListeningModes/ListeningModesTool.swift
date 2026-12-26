// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import NoonCore
import Observation

@MainActor
@Observable
final class ListeningModesTool: NoonTool {
    private struct Request {
        let command: ListeningCommand
        let deviceID: UInt32?
    }

    let shortcuts: ShortcutBindings
    private let hardware: any ListeningHardware
    private let control: ListeningControl
    private let observation: AudioObservation?
    private(set) var output: Result<ListeningDevice, ListeningError>?
    private var requested: Request?
    private(set) var failure: ListeningError?
    @ObservationIgnored private var readTask: Task<Void, Never>?
    @ObservationIgnored private var writeTask: Task<Void, Never>?
    @ObservationIgnored private var running = false
    @ObservationIgnored private var visible = false
    @ObservationIgnored var onResult: ((ListeningCommand, Result<ListeningDevice, ListeningError>) -> Void)?

    var pending: ListeningCommand? { requested?.command }
    var status: ListeningStatus { ListeningStatus(output) }
    var device: ListeningDevice? { status.device }

    init(
        hardware: any ListeningHardware = CoreAudioHeadphones(),
        shortcuts: ShortcutBindings,
        observation: AudioObservation? = AudioObservation(),
        interval: Duration = .milliseconds(80)
    ) {
        self.hardware = hardware
        self.control = ListeningControl(hardware: hardware, interval: interval)
        self.shortcuts = shortcuts
        self.observation = observation
    }

    func start() {
        running = true
        shortcuts.start { [weak self] in self?.perform(.toggle) }
    }

    func setPanelVisible(_ visible: Bool) {
        self.visible = visible
        if visible {
            failure = nil
            output = nil
            observation?.start { [weak self] in self?.refresh() }
            refresh()
        } else {
            observation?.stop()
            readTask?.cancel()
            output = nil
        }
    }

    func stop() {
        running = false
        visible = false
        shortcuts.stop()
        observation?.stop()
        readTask?.cancel()
        writeTask?.cancel()
        requested = nil
        output = nil
        failure = nil
    }

    func menuStatus() -> ListeningStatus {
        guard running else { return ListeningStatus(nil) }
        do { return ListeningStatus(.success(try hardware.read())) }
        catch { return ListeningStatus(.failure(error)) }
    }

    func refresh() {
        guard running, visible, pending == nil else { return }
        readTask?.cancel()
        readTask = Task { [weak self, control] in
            let result = await control.read()
            guard !Task.isCancelled else { return }
            self?.output = result
            self?.failure = nil
        }
    }

    func perform(_ command: ListeningCommand, expecting deviceID: UInt32? = nil) {
        guard running, !shortcuts.recording else { return }
        let request = Request(command: command, deviceID: deviceID)
        if requested != nil {
            // An explicit selection can supersede another click. Never replay relative toggles.
            guard command != .toggle, let deviceID, deviceID == device?.id, status.allows(command) else { return }
            requested = request
            return
        }

        readTask?.cancel()
        requested = request
        failure = nil
        writeTask = Task { [weak self, control] in
            var active = request
            var result = await Self.execute(control, active)
            guard let self else { return }
            // Keep writes serial. Only continue after confirmation on the same output.
            while case .success(let actual) = result, !Task.isCancelled,
                  let latest = self.requested, latest.command != active.command,
                  latest.deviceID == actual.id, latest.command.mode != actual.mode {
                active = latest
                result = await Self.execute(control, active)
            }
            guard self.running, !Task.isCancelled else { return }
            switch result {
            case .success:
                if self.visible { self.output = result }
            case let .failure(error) where self.visible:
                let snapshot = await control.read()
                guard self.running, !Task.isCancelled else { return }
                if self.visible {
                    self.output = snapshot
                    self.failure = error
                }
            case .failure:
                break
            }
            self.requested = nil
            self.onResult?(active.command, result)
        }
    }

    private static func execute(
        _ control: ListeningControl, _ request: Request
    ) async -> Result<ListeningDevice, ListeningError> {
        do { return .success(try await control.perform(request.command, expecting: request.deviceID)) }
        catch { return .failure(error) }
    }
}
