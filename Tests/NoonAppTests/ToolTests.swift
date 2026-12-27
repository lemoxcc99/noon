// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Carbon.HIToolbox
import NoonCore
import Testing
@testable import NoonApp

@MainActor
struct ToolTests {
    private let first = KeyChord.defaultToggle
    private let second = KeyChord(keyCode: UInt32(kVK_ANSI_T), modifiers: UInt32(cmdKey | controlKey))

    @Test("Control Shift N works on first launch and clearing it survives relaunch")
    func defaultShortcut() {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        let bindings = fixture.bindings()
        var presses = 0
        bindings.start { presses += 1 }
        #expect(bindings.saved?.label(in: .english) == "⌃⇧N")
        #expect(fixture.keys.actions.count == 1)
        fixture.keys.press(first)
        #expect(presses == 1)
        bindings.clear()
        bindings.stop()

        let reopened = fixture.bindings()
        reopened.start { presses += 1 }
        #expect(reopened.saved == nil)
        #expect(fixture.keys.actions.isEmpty)
        fixture.keys.press(first)
        #expect(presses == 1)
        reopened.bind(second)
        reopened.stop()
        #expect(fixture.bindings().saved == second)
    }

    @Test("A busy default never overrides another app and a custom shortcut takes precedence")
    func unavailableDefault() {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        fixture.keys.blocked = first
        let bindings = fixture.bindings()
        bindings.start {}
        #expect(bindings.failed)
        #expect(fixture.keys.actions.isEmpty)
        bindings.bind(second)
        #expect(!bindings.failed)
        bindings.stop()

        fixture.keys.blocked = nil
        let reopened = fixture.bindings()
        var presses = 0
        reopened.start { presses += 1 }
        #expect(reopened.saved == second)
        #expect(fixture.keys.actions.count == 1)
        fixture.keys.press(first)
        #expect(presses == 0)
        fixture.keys.press(second)
        #expect(presses == 1)
        reopened.stop()
    }

    @Test("The catalog exposes only Listening Modes, even with legacy preferences")
    func listeningModesOnly() {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        fixture.defaults.set(true, forKey: "tools.images.enabled")
        let tools = fixture.makeRuntime()
        defer { tools.shutdown() }
        #expect(tools.catalog.map(\.id) == [.listeningModes])
        #expect(tools.isEnabled(.listeningModes))
        tools.setEnabled(false, for: .listeningModes)
        #expect(tools.isEmpty)
    }

    @Test("Only the saved toggle is restored when upgrading from three bindings")
    func legacyShortcuts() throws {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        let third = KeyChord(keyCode: UInt32(kVK_ANSI_B), modifiers: UInt32(controlKey | optionKey))
        let encoder = JSONEncoder()
        fixture.defaults.set(try encoder.encode(first), forKey: "tools.airpods.shortcuts.toggle")
        fixture.defaults.set(try encoder.encode(second), forKey: "tools.airpods.shortcuts.noiseCancellation")
        fixture.defaults.set(try encoder.encode(third), forKey: "tools.airpods.shortcuts.transparency")

        let bindings = fixture.bindings()
        var presses = 0
        bindings.start { presses += 1 }
        #expect(bindings.saved == first)
        #expect(fixture.keys.actions.count == 1)
        fixture.keys.press(second)
        fixture.keys.press(third)
        #expect(presses == 0)
        fixture.keys.press(first)
        #expect(presses == 1)
        bindings.clear()
        bindings.stop()
        let reopened = fixture.bindings()
        reopened.start { presses += 1 }
        #expect(reopened.saved == nil)
        #expect(fixture.keys.actions.isEmpty)
        reopened.stop()
    }

    @Test("Recording suppresses the shortcut, and a conflict preserves the previous combination")
    func conflicts() {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        let bindings = fixture.bindings()
        var received = 0
        bindings.start { received += 1 }
        #expect(fixture.keys.actions.count == 1)
        bindings.beginRecording()
        fixture.keys.press(first)
        #expect(received == 0)
        bindings.cancelRecording()
        #expect(fixture.keys.actions.count == 1)
        fixture.keys.blocked = second
        bindings.beginRecording()
        bindings.bind(second)
        #expect(bindings.issue == .conflict)
        #expect(bindings.saved == first)
        fixture.keys.press(first)
        #expect(received == 1)
        fixture.keys.blocked = nil
        bindings.bind(second)
        fixture.keys.press(first)
        fixture.keys.press(second)
        #expect(received == 2)
        #expect(fixture.keys.actions.count == 1)
        bindings.stop()
        #expect(fixture.keys.actions.isEmpty)
    }

    @Test("Recording validates chords, Esc rolls back, Delete unbinds and clears persisted settings")
    func recording() throws {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        let bindings = fixture.bindings()
        bindings.start {}
        defer { bindings.stop() }
        let event: (Int, NSEvent.ModifierFlags) throws -> NSEvent = { code, flags in
            try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                keyCode: UInt16(code)
            ))
        }
        #expect(first.label(in: .english) == "⌃⇧N")
        #expect(first.keyLabels(in: .english) == ["⌃", "⇧", "N"])
        let space = KeyChord(keyCode: UInt32(kVK_Space), modifiers: KeyChord.modifierMask)
        #expect(space.keyLabels(in: .english) == ["⌃", "⌥", "⇧", "⌘", "Space"])
        #expect(second.label(in: .english) == "⌃⌘T")
        #expect(!KeyChord(keyCode: 987, modifiers: UInt32(cmdKey)).isValid)
        bindings.beginRecording()
        let invalid = try event(kVK_ANSI_N, [.shift])
        #expect(bindings.capture(invalid))
        #expect(bindings.issue == .invalid)
        let appKey = try event(kVK_ANSI_C, [.command])
        #expect(bindings.capture(appKey))
        #expect(bindings.saved == first)
        let valid = try event(kVK_ANSI_T, [.control, .command, .capsLock])
        #expect(bindings.capture(valid))
        #expect(bindings.saved == second)
        #expect(fixture.bindings().saved == second)
        bindings.beginRecording()
        let escape = try event(kVK_Escape, [])
        #expect(bindings.capture(escape))
        #expect(bindings.saved == second)
        #expect(bindings.recording == false)
        bindings.beginRecording()
        let delete = try event(kVK_Delete, [])
        #expect(bindings.capture(delete))
        #expect(bindings.saved == nil)
        #expect(fixture.bindings().saved == nil)
    }

    @Test("Disabled tools are never constructed at launch, stop immediately and restore their keys on re-enable")
    func lifecycle() throws {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        var built = 0
        fixture.defaults.set(false, forKey: ToolID.listeningModes.preference)
        let tools = ToolRuntime(defaults: fixture.defaults, catalog: [
            .listeningModes { built += 1; return fixture.makeTool() }
        ])
        defer { tools.shutdown() }
        #expect(built == 0)
        #expect(tools.listeningModes == nil)
        #expect(tools.isEmpty)
        tools.setEnabled(true, for: .listeningModes)
        tools.setEnabled(true, for: .listeningModes)
        #expect(built == 1)
        let tool = try #require(tools.listeningModes)
        #expect(tool.shortcuts.saved == first)
        #expect(fixture.keys.actions.count == 1)
        tools.setEnabled(false, for: .listeningModes)
        #expect(fixture.keys.actions.isEmpty)
        #expect(!fixture.defaults.bool(forKey: ToolID.listeningModes.preference))
        #expect(tools.listeningModes == nil)
        fixture.keys.blocked = first
        tools.setEnabled(true, for: .listeningModes)
        #expect(built == 2)
        #expect(tools.listeningModes?.shortcuts.failed == true)
        #expect(fixture.keys.actions.isEmpty)
        fixture.keys.blocked = nil
        tools.setEnabled(false, for: .listeningModes)
        tools.setEnabled(true, for: .listeningModes)
        #expect(fixture.keys.actions.count == 1)
        #expect(tools.listeningModes?.shortcuts.saved == first)
        tools.shutdown()
        #expect(fixture.keys.actions.isEmpty)
    }

    @Test("Panel and global keys share one serial operation while settings own shortcut recording")
    func dispatch() async throws {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        let tools = fixture.makeRuntime()
        defer { tools.shutdown() }
        let tool = try #require(tools.listeningModes)
        #expect(tool.shortcuts.saved == first)
        var results: [Result<ListeningDevice, ListeningError>] = []
        tool.onResult = { _, result in results.append(result) }
        tools.setPanelVisible(true)
        tool.perform(.transparency, expecting: 123)
        fixture.keys.press(first)
        try await waitUntil { !results.isEmpty }
        #expect(tool.device?.mode == .transparency)
        #expect(fixture.headphones.writes.withLock { $0 } == [.transparency])
        tool.shortcuts.beginRecording()
        tools.setPanelVisible(false)
        #expect(tool.shortcuts.recording)
        #expect(fixture.keys.actions.isEmpty)
        tool.shortcuts.cancelRecording()
        #expect(fixture.keys.actions.count == 1)
        fixture.keys.press(first)
        try await waitUntil { results.count == 2 }
        fixture.keys.press(first)
        try await waitUntil { results.count == 3 }
        #expect(fixture.headphones.writes.withLock { $0 } == [.transparency, .noiseCancellation, .transparency])
        fixture.headphones.mode.withLock { $0 = nil }
        fixture.keys.press(first)
        try await waitUntil { results.count == 4 }
        #expect(results.last == .failure(.selectHeadphones))
        #expect(!tools.panelVisible)
        #expect(fixture.headphones.writes.withLock { $0.count } == 3)
    }

    @Test("Rapid explicit clicks coalesce, without reporting intermediate success")
    func latestSelection() async throws {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        let tools = fixture.makeRuntime()
        defer { tools.shutdown() }
        let tool = try #require(tools.listeningModes)
        var results: [Result<ListeningDevice, ListeningError>] = []
        tool.onResult = { _, result in results.append(result) }
        tools.setPanelVisible(true)
        try await waitUntil { tool.device != nil }

        tool.perform(.transparency, expecting: 123)
        tool.perform(.noiseCancellation, expecting: 456)
        #expect(tool.pending == .transparency)
        tool.perform(.noiseCancellation, expecting: 123)
        #expect(tool.pending == .noiseCancellation)
        tool.perform(.transparency, expecting: 123)
        #expect(tool.pending == .transparency)
        #expect(tool.device?.mode == .noiseCancellation)
        #expect(results.isEmpty)
        try await waitUntil { tool.pending == nil }
        #expect(results.count == 1)
        #expect(tool.device?.mode == .transparency)
        #expect(fixture.headphones.writes.withLock { $0 } == [.transparency])
    }

    @Test("A timeout rolls the selection back to the real mode and a disconnect drops queued clicks")
    func selectionRollback() async throws {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        let tools = fixture.makeRuntime()
        defer { tools.shutdown() }
        let tool = try #require(tools.listeningModes)
        var results: [Result<ListeningDevice, ListeningError>] = []
        tool.onResult = { _, result in results.append(result) }
        tools.setPanelVisible(true)
        try await waitUntil { tool.device != nil }
        fixture.headphones.ignoreWrites.withLock { $0 = true }
        tool.perform(.transparency, expecting: 123)
        #expect(tool.pending == .transparency)
        try await waitUntil { tool.pending == nil }
        #expect(tool.failure == .unconfirmed)
        #expect(tool.device?.mode == .noiseCancellation)
        #expect(results == [.failure(.unconfirmed)])

        tool.perform(.transparency, expecting: 123)
        tool.perform(.noiseCancellation, expecting: 123)
        try await waitUntil { fixture.headphones.writes.withLock { $0.count == 2 } }
        fixture.headphones.mode.withLock { $0 = nil }
        try await waitUntil { tool.pending == nil }
        #expect(tool.status.issue == .selectHeadphones)
        #expect(results.last == .failure(.selectHeadphones))
        #expect(fixture.headphones.writes.withLock { $0 } == [.transparency, .transparency])
    }

    @Test("Shortcuts bound offline stay available across output changes but only write to ready headphones")
    func connectionChanges() async throws {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        fixture.headphones.mode.withLock { $0 = nil }
        let tools = fixture.makeRuntime()
        defer { tools.shutdown() }
        let tool = try #require(tools.listeningModes)
        var results: [Result<ListeningDevice, ListeningError>] = []
        tool.onResult = { _, result in results.append(result) }

        tools.setPanelVisible(true)
        try await waitUntil { tool.status.issue == .selectHeadphones }
        #expect(!ListeningCommand.allCases.contains(where: tool.status.allows))
        let offlineHint = tool.status.detailKey
        #expect(tool.shortcuts.saved == first)
        fixture.keys.press(first)
        try await waitUntil { results.count == 1 }
        #expect(results.last == .failure(.selectHeadphones))

        fixture.headphones.issue.withLock { $0 = .selectOutput }
        tool.refresh()
        try await waitUntil { tool.status.issue == .selectOutput }
        #expect(!ListeningCommand.allCases.contains(where: tool.status.allows))
        #expect(tool.status.detailKey != offlineHint)
        fixture.keys.press(first)
        try await waitUntil { results.count == 2 }
        #expect(results.last == .failure(.selectOutput))
        #expect(fixture.headphones.writes.withLock { $0.isEmpty })

        fixture.headphones.mode.withLock { $0 = .noiseCancellation }
        fixture.headphones.issue.withLock { $0 = nil }
        tool.refresh()
        try await waitUntil { tool.status.allows(.toggle) }
        #expect(tool.failure == nil)
        #expect(tool.status.detailKey != offlineHint)
        fixture.keys.press(first)
        try await waitUntil { results.count == 3 }
        #expect(tool.device?.mode == .transparency)

        // Disconnect just before the next press, while the panel still has a valid snapshot.
        fixture.headphones.mode.withLock { $0 = nil }
        fixture.keys.press(first)
        try await waitUntil { results.count == 4 }
        #expect(results.last == .failure(.selectHeadphones))
        #expect(tool.status.device == nil)
        #expect(tool.status.detailKey == offlineHint)
        #expect(!tool.status.allows(.toggle))
        #expect(tool.shortcuts.saved == first)
        #expect(fixture.headphones.writes.withLock { $0 } == [.transparency])
    }

    @Test("Checking, incompatible, unreadable and read-only states never offer a write")
    func unavailableStates() {
        let device = ListeningDevice(
            id: 1, name: "Wireless Headphones", mode: .noiseCancellation,
            supportsNoiseCancellation: true, supportsTransparency: true, isWritable: false
        )
        let readOnly = ListeningStatus(.success(device))
        #expect(readOnly.issue == .readOnly)
        #expect(readOnly.device?.mode == .noiseCancellation)
        #expect(ListeningStatus(nil).isChecking)
        for status in [ListeningStatus(nil), .init(.failure(.unsupported)), .init(.failure(.unreadable)), readOnly] {
            #expect(!ListeningCommand.allCases.contains(where: status.allows))
            #expect(!status.detailKey.isEmpty)
        }
    }

    @Test("Disabling during recording preserves the last valid shortcut and reserves Command-comma for Settings")
    func settingsShortcut() throws {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        let tools = fixture.makeRuntime()
        defer { tools.shutdown() }
        let tool = try #require(tools.listeningModes)
        tool.shortcuts.bind(second)
        tool.shortcuts.beginRecording()
        tool.shortcuts.bind(KeyChord(keyCode: UInt32(kVK_ANSI_Comma), modifiers: UInt32(cmdKey)))
        #expect(tool.shortcuts.issue == .invalid)
        tools.setEnabled(false, for: .listeningModes)
        #expect(!tool.shortcuts.recording)
        #expect(fixture.keys.actions.isEmpty)
        tools.setEnabled(true, for: .listeningModes)
        #expect(tools.listeningModes?.shortcuts.saved == second)
        #expect(fixture.keys.actions.count == 1)
    }

    @Test("Listening Modes keeps legacy choices, and a second tool does not inherit its shortcut")
    func scopedPreferences() throws {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        fixture.defaults.set(false, forKey: "tools.airpods.enabled")
        fixture.defaults.set(try JSONEncoder().encode(second), forKey: "tools.airpods.shortcuts.toggle")
        let tools = fixture.makeRuntime()
        defer { tools.shutdown() }
        #expect(tools.isEmpty)
        #expect(tools.catalog.first?.titleKey == "Listening Modes")
        #expect(tools.catalog.first?.symbol == "headphones")
        tools.setEnabled(true, for: .listeningModes)
        let listening = try #require(tools.listeningModes)
        #expect(listening.shortcuts.saved == second)
        let id = ToolID(rawValue: "sample")
        let other = ShortcutBindings(defaults: fixture.defaults, registry: fixture.keys, toolID: id)
        #expect(other.saved == nil)
        #expect(other.defaultKey == nil)
        other.start {}
        other.bind(second)
        #expect(other.issue == .conflict)
        #expect(listening.shortcuts.saved == second)
        other.bind(first)
        #expect(fixture.keys.actions.count == 2)
        other.stop()
        tools.setEnabled(false, for: .listeningModes)
        #expect(fixture.keys.actions.isEmpty)
        #expect(ShortcutBindings(defaults: fixture.defaults, registry: fixture.keys, toolID: id).saved == first)
        #expect(fixture.bindings().saved == second)
    }

    @Test("The panel uses the reported device name and a neutral fallback for anonymous headphones")
    func neutralNames() throws {
        let headphones = TestHeadphones()
        headphones.name.withLock { $0 = "Studio Headphones - Find My" }
        let named = try headphones.read()
        #expect(named.panelName(in: .english) == "Studio Headphones")
        #expect(named.displayName(in: .english) == "Studio Headphones - Find My")
        headphones.name.withLock { $0 = "  " }
        let unnamed = try headphones.read()
        #expect(unnamed.panelName(in: .english) == "Headphones")
        #expect(unnamed.displayName(in: .english) == "Headphones")
    }

    @Test("A stale menu bar anchor cannot pull the panel down to the desktop origin")
    func panelPlacement() {
        let display = NSRect(x: -900, y: -160, width: 900, height: 700)
        let size = NSSize(width: 356, height: 167)
        func frame(_ rect: NSRect?) -> NSRect {
            WorkbenchPanelController.placement(size: size, anchor: rect, visible: display)
        }
        let placeholder = NSRect(x: -44, y: -160, width: 22, height: 22)
        #expect(frame(placeholder) == frame(nil))
        #expect(frame(nil).maxY == display.maxY - 12)
        let valid = NSRect(x: -510, y: 540, width: 24, height: 24)
        #expect(frame(valid).maxY == display.maxY - 6)
        #expect(frame(valid).midX == valid.midX)
        #expect(frame(NSRect(x: -24, y: 516, width: 24, height: 24)).maxY == 510)
        #expect(frame(NSRect(x: -24, y: 540, width: 24, height: 24)).maxX == display.maxX - 8)
        #expect(frame(NSRect(x: -900, y: 540, width: 24, height: 24)).minX == display.minX + 8)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Timed out waiting for the command result")
    }
}
