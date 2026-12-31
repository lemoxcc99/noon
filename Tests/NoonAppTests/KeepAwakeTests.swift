// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing
@testable import NoonApp

@MainActor
struct KeepAwakeTests {
    @Test("Opening the panel or re-enabling the tool never repeats the launch session")
    func launchPreference() throws {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        var leases = 0
        func launch() -> ToolRuntime {
            let tools = ToolRuntime(defaults: fixture.defaults, catalog: [.keepAwake {
                KeepAwakeTool(defaults: fixture.defaults, registry: fixture.keys) { display, seconds in
                    #expect(display)
                    #expect(seconds > 1790 && seconds <= 1800)
                    leases += 1
                    return NSObject()
                }
            }])
            tools.applicationDidLaunch()
            return tools
        }
        let first = launch()
        let initial = try #require(first.keepAwake)
        #expect(!initial.startOnLaunch && !initial.isEngaged)
        initial.defaultDuration = .thirty
        initial.setKeepDisplayOn(true)
        initial.startOnLaunch = true
        #expect(!initial.isEngaged)
        first.shutdown()

        let next = launch()
        let active = try #require(next.keepAwake)
        let session = try #require(active.session)
        #expect(session.duration == .thirty)
        next.setPanelVisible(true)
        next.setPanelVisible(false)
        #expect(active.session == session)
        next.setEnabled(false, for: .keepAwake)
        #expect(!active.isEngaged)
        next.setEnabled(true, for: .keepAwake)
        #expect(next.keepAwake?.startOnLaunch == true)
        #expect(next.keepAwake?.isEngaged == false)
        next.setEnabled(false, for: .keepAwake)
        next.shutdown()

        let disabled = launch()
        #expect(disabled.keepAwake == nil)
        disabled.setEnabled(true, for: .keepAwake)
        disabled.keepAwake?.startOnLaunch = false
        disabled.shutdown()
        let last = launch()
        #expect(last.keepAwake?.isEngaged == false)
        #expect(leases == 1)
        last.shutdown()
    }

    @Test("A stale timeline sample cannot show an extra second after switching durations")
    func countdown() {
        let end = Date(timeIntervalSince1970: 10_000)
        let halfHour = AwakeSession(duration: .thirty, end: end)
        #expect(halfHour.countdown(at: end.addingTimeInterval(-1800.2)) == "30:00")
        #expect(halfHour.countdown(at: end.addingTimeInterval(-1798.5)) == "29:59")
        #expect(halfHour.countdown(at: end.addingTimeInterval(0.1)) == "00:00")
        #expect(AwakeSession(duration: nil, end: end).countdown(at: end.addingTimeInterval(-3601)) == "1:00:01")
        #expect(AwakeSession(duration: .indefinite, end: nil).countdown(at: end) == nil)
    }

    @Test("A shortcut starts a bounded session that survives dismissal and releases on toggle or unload")
    func lifetime() throws {
        let f = ToolFixture()
        defer { f.cleanup() }
        weak var held: NSObject?
        let tool = KeepAwakeTool(defaults: f.defaults, registry: f.keys) { display, seconds in
            #expect(!display)
            #expect(seconds > 3590 && seconds <= 3600)
            let lease = NSObject()
            held = lease
            return lease
        }
        tool.start()
        #expect(held == nil)
        f.keys.press(.defaultKeepAwake)
        let session = try #require(tool.session)
        #expect(session.duration == .hour)
        #expect(session.end != nil)
        tool.setPanelVisible(true)
        tool.setPanelVisible(false)
        #expect(held != nil)
        f.keys.press(.defaultKeepAwake)
        #expect(held == nil)
        #expect(tool.session == nil)
        f.keys.press(.defaultKeepAwake)
        #expect(held != nil)
        tool.stop()
        #expect(f.keys.actions.isEmpty)
        #expect(held == nil)
        #expect(tool.session == nil)
    }

    @Test("Changing the display option preserves the deadline and a failed replacement keeps the previous assertion")
    func replacement() throws {
        let f = ToolFixture()
        defer { f.cleanup() }
        var reject = false
        var displayEnabled = false
        weak var held: NSObject?
        let tool = KeepAwakeTool(defaults: f.defaults, registry: f.keys) { display, _ in
            if reject { throw CocoaError(.featureUnsupported) }
            displayEnabled = display
            let lease = NSObject()
            held = lease
            return lease
        }
        tool.start()
        tool.defaultDuration = .twoHours
        tool.choose(.fifteen)
        let original = try #require(tool.session)
        #expect(original.duration == .fifteen)
        tool.setKeepDisplayOn(true)
        #expect(tool.session == original)
        #expect(displayEnabled)
        reject = true
        tool.setKeepDisplayOn(false)
        #expect(tool.keepDisplayOn && tool.failed)
        tool.choose(.eightHours)
        #expect(held != nil)
        #expect(tool.session == original)
        tool.choose(.fifteen)
        #expect(held == nil)
        tool.toggle()
        #expect(tool.failed && !tool.isEngaged)
        tool.stop()
        let restored = KeepAwakeTool(defaults: f.defaults, registry: f.keys) { _, _ in NSObject() }
        restored.start()
        #expect(!restored.isEngaged)
        #expect(restored.keepDisplayOn)
        f.keys.press(.defaultKeepAwake)
        #expect(restored.session?.duration == .twoHours)
        restored.stop()
    }

    @Test("A hidden deadline releases its assertion and an obsolete timer cannot cancel a new session")
    func expiry() async throws {
        let f = ToolFixture()
        defer { f.cleanup() }
        weak var held: NSObject?
        let tool = KeepAwakeTool(defaults: f.defaults, registry: f.keys) { _, _ in
            let lease = NSObject()
            held = lease
            return lease
        }
        tool.start()
        tool.activate(until: Date().addingTimeInterval(0.08))
        #expect(tool.isEngaged)
        try await Task.sleep(for: .milliseconds(200))
        #expect(held == nil)
        #expect(!tool.isEngaged)
        tool.activate(until: Date().addingTimeInterval(0.08))
        tool.choose(.indefinite)
        try await Task.sleep(for: .milliseconds(200))
        #expect(held != nil)
        #expect(tool.session?.duration == .indefinite)
        #expect(tool.session?.end == nil)
        tool.stop()
        tool.toggle()
        #expect(held == nil)
    }

    @Test("Until chooses the next wall-clock time, rolling past times over midnight")
    func untilTomorrow() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let now = Date(timeIntervalSince1970: 23 * 3600)
        let selected = Date(timeIntervalSince1970: 1.5 * 3600 + 11)
        let end = AwakeSession.nextEnd(at: selected, after: now, calendar: calendar)
        #expect(end.timeIntervalSince(now) == 2.5 * 3600)
        #expect(AwakeSession.nextEnd(at: now, after: selected, calendar: calendar) == now)
    }

    @Test("Tool selection is independent of power ownership and shortcuts never steal another binding")
    func toolSwitching() throws {
        let f = ToolFixture()
        defer { f.cleanup() }
        let tools = ToolRuntime(defaults: f.defaults, catalog: [
            .listeningModes(f.makeTool),
            .keepAwake { KeepAwakeTool(defaults: f.defaults, registry: f.keys) { _, _ in NSObject() } }
        ])
        defer { tools.shutdown() }
        #expect(f.keys.actions.count == 2)
        tools.setPanelVisible(true)
        let tool = try #require(tools.keepAwake)
        tools.select(.keepAwake)
        #expect(tool.panelVisible)
        tool.shortcuts.bind(.defaultToggle)
        #expect(tool.shortcuts.issue == .conflict)
        f.keys.press(.defaultKeepAwake)
        tools.select(.listeningModes)
        #expect(!tool.panelVisible)
        #expect(tools.tool(.keepAwake)?.isEngaged == true)
        tools.setPanelVisible(false)
        #expect(tool.isEngaged)
        tools.select(.keepAwake)
        tools.setEnabled(false, for: .keepAwake)
        #expect(!tool.isEngaged)
        #expect(tools.current?.id == .listeningModes)
        #expect(f.keys.actions.count == 1)
        tools.setEnabled(true, for: .keepAwake)
        #expect(tools.keepAwake?.isEngaged == false)
        f.keys.press(.defaultKeepAwake)
        let second = try #require(tools.keepAwake)
        #expect(second.isEngaged)
        tools.shutdown()
        #expect(!second.isEngaged)
        #expect(f.keys.actions.isEmpty)
    }
}
