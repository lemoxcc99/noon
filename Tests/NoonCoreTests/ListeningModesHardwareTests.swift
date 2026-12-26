// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import NoonCore
import Testing

@Suite(.enabled(if: ProcessInfo.processInfo.environment["NOON_LISTENING_MODES_ROUND_TRIP"] == "1"))
struct ListeningModesHardwareTests {
    @Test("Switch the selected headphones once and restore the original mode on the same output")
    func roundTrip() async throws {
        let hardware = CoreAudioHeadphones()
        let control = ListeningControl(hardware: hardware)
        let original = try hardware.read()
        let restore: ListeningCommand
        switch original.mode {
        case .noiseCancellation: restore = .noiseCancellation
        case .transparency: restore = .transparency
        case .adaptive, .off:
            Issue.record("Start in Noise Cancellation or Transparency so the initial mode can be restored.")
            return
        }
        let expected = try ListeningCommand.toggle.target(for: original)
        do {
            let changed = try await control.perform(.toggle, expecting: original.id)
            #expect(changed.mode == expected)
            try await Task.sleep(for: .milliseconds(400))
            let settled = try hardware.read()
            #expect(settled.id == original.id)
            #expect(settled.mode == expected)
        } catch {
            Issue.record(error)
        }

        let restored = try await Task.detached {
            try await control.perform(restore, expecting: original.id)
        }.value
        #expect(restored.id == original.id)
        #expect(restored.mode == original.mode)
        try await Task.sleep(for: .milliseconds(400))
        let finalReading = try hardware.read()
        #expect(finalReading.id == original.id)
        #expect(finalReading.mode == original.mode)
    }
}
