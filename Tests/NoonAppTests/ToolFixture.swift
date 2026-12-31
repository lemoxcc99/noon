// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import NoonCore
import ServiceManagement
import Synchronization
@testable import NoonApp

@MainActor
final class TestLoginItem: LoginItemService {
    var status: SMAppService.Status? = .notRegistered
    var writes: [Bool] = []
    var settingsOpened = false
    var change: ((Bool) async throws -> Void)?

    func setEnabled(_ enabled: Bool) async throws {
        writes.append(enabled)
        if let change { try await change(enabled) }
        else { status = enabled ? .enabled : .notRegistered }
    }

    func openSettings() { settingsOpened = true }
}

@MainActor
final class TestKeys: HotKeyRegistering {
    private var next: UInt32 = 0
    var blocked: KeyChord?
    var actions: [UInt32: (KeyChord, @MainActor () -> Void)] = [:]

    func register(_ chord: KeyChord, action: @escaping @MainActor () -> Void) -> UInt32? {
        guard blocked != chord, !actions.values.contains(where: { $0.0 == chord }) else { return nil }
        next += 1
        actions[next] = (chord, action)
        return next
    }

    func unregister(_ token: UInt32) {
        actions.removeValue(forKey: token)
    }

    func press(_ key: KeyChord) {
        actions.values.first { $0.0 == key }?.1()
    }
}

final class TestHeadphones: ListeningHardware {
    let mode = Mutex<ListeningMode?>(.noiseCancellation)
    let name = Mutex("Studio Headphones")
    let ignoreWrites = Mutex(false)
    let issue = Mutex<ListeningError?>(nil)
    let writes = Mutex<[ListeningMode]>([])

    func read() throws(ListeningError) -> ListeningDevice {
        if let error = issue.withLock({ $0 }) { throw error }
        guard let current = mode.withLock({ $0 }) else { throw .selectHeadphones }
        return ListeningDevice(
            id: 123, name: name.withLock { $0 }, mode: current,
            supportsNoiseCancellation: true, supportsTransparency: true, isWritable: true
        )
    }

    func write(_ value: ListeningMode, to deviceID: UInt32) throws(ListeningError) {
        guard deviceID == 123 else { throw .outputChanged }
        writes.withLock { $0.append(value) }
        if !ignoreWrites.withLock({ $0 }) { mode.withLock { $0 = value } }
    }
}

@MainActor
struct ToolFixture {
    private let suite = "app.noon.tests.\(UUID().uuidString)"
    let defaults: UserDefaults
    let keys = TestKeys()
    let headphones = TestHeadphones()

    init() {
        defaults = UserDefaults(suiteName: suite)!
    }

    func bindings() -> ShortcutBindings { ShortcutBindings(defaults: defaults, registry: keys) }

    func makeTool() -> ListeningModesTool {
        ListeningModesTool(hardware: headphones, shortcuts: bindings(), observation: nil, interval: .milliseconds(3))
    }

    func makeRuntime() -> ToolRuntime {
        ToolRuntime(defaults: defaults, catalog: [.listeningModes(makeTool)])
    }

    func cleanup() { defaults.removePersistentDomain(forName: suite) }
}
