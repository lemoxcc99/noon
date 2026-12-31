// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Carbon.HIToolbox
import NoonCore
import SwiftUI
import Testing
@testable import NoonApp

@MainActor
private final class SampleTool: NoonTool {
    let number: Int
    let shortcutBindings: ShortcutBindings?
    private(set) var visible = false

    init(number: Int, binding: ShortcutBindings?) {
        self.number = number
        self.shortcutBindings = binding
    }

    func start() { shortcutBindings?.start {} }
    func stop() { visible = false; shortcutBindings?.stop() }
    func setPanelVisible(_ visible: Bool) { self.visible = visible }
    func quickActions(openSettings: @escaping () -> Void) -> AnyView {
        AnyView(Text("Test \(number)").frame(maxWidth: .infinity, minHeight: 36, alignment: .leading))
    }
    var settingsContent: AnyView? {
        AnyView(Text("Tool-specific preference \(number)").frame(minHeight: 36))
    }
}

@MainActor
private final class TrackedHotKeys: HotKeyRegistering {
    private(set) var token: UInt32?

    func register(_ chord: KeyChord, action: @escaping @MainActor () -> Void) -> UInt32? {
        let registration = GlobalHotKeys.shared.register(chord, action: action)
        token = registration
        return registration
    }

    func unregister(_ token: UInt32) {
        GlobalHotKeys.shared.unregister(token)
        if self.token == token { self.token = nil }
    }
}

@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NOON_DESKTOP_TESTS"] == "1"))
struct DesktopTests {
    @Test("Carbon delivers press and release, ignores held keys and frees the combination")
    func carbon() throws {
        _ = NSApplication.shared
        let registry = GlobalHotKeys.shared
        let chord = KeyChord(keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(controlKey | optionKey | shiftKey | cmdKey))
        var presses = 0
        let token = try #require(registry.register(chord) { presses += 1 })
        defer { registry.unregister(token) }
        #expect(registry.register(chord) { } == nil)
        try dispatch(kEventHotKeyPressed, token: token)
        try dispatch(kEventHotKeyPressed, token: token)
        #expect(presses == 1)
        try dispatch(kEventHotKeyReleased, token: token)
        try dispatch(kEventHotKeyPressed, token: token)
        try dispatch(kEventHotKeyReleased, token: token)
        #expect(presses == 2)
        registry.unregister(token)
        let second = try #require(registry.register(chord) {})
        registry.unregister(second)
    }

    @Test("The clicked segment highlights while the device is still confirming")
    func modeFeedback() async throws {
        _ = NSApplication.shared
        let fixture = ToolFixture()
        fixture.defaults.set(false, forKey: ToolID.keepAwake.preference)
        fixture.defaults.set(false, forKey: ToolID.systemMonitor.preference)
        let root = CompositionRoot(defaults: fixture.defaults) {
            ListeningModesTool(hardware: fixture.headphones, shortcuts: fixture.bindings(), observation: nil)
        }
        defer {
            root.panelController.dismiss(restorePreviousApp: true)
            root.shutdown()
            fixture.cleanup()
        }
        root.openPanel()
        let visiblePanel = NSApp.windows.compactMap { $0 as? WorkbenchPanel }.first(where: \.isVisible)
        let panel = try #require(visiblePanel)
        panel.appearance = NSAppearance(named: .darkAqua)
        try await settle()
        let tool = try #require(root.tools.listeningModes)
        let initialFrame = panel.frame
        func checkHighlight(_ command: ListeningCommand, name: String) async throws {
            try await Task.sleep(for: .milliseconds(160))
            let image = try snapshot(panel, name: name)
            // Sample the margins inside each segment, away from localized text and icons.
            func brightness(at x: CGFloat) throws -> CGFloat {
                let px = Int(x * CGFloat(image.pixelsWide) / initialFrame.width)
                let py = Int(87 * CGFloat(image.pixelsHigh) / initialFrame.height)
                let color = try #require(image.colorAt(x: px, y: py))
                return try #require(color.usingColorSpace(.sRGB)).brightnessComponent
            }
            let right = command == .transparency
            let selected = try brightness(at: right ? 311 : 40)
            let other = try brightness(at: right ? 40 : 311)
            #expect(selected > other + 0.10)
            #expect(other < 0.25)
            #expect(tool.pending == command)
            #expect(tool.device?.mode == .noiseCancellation)
            #expect(panel.frame == initialFrame)
        }

        try click(in: panel, x: 262, fromTop: 87)
        try await checkHighlight(.transparency, name: "switching")
        // Reversing direction during confirmation must not drop the second click.
        try click(in: panel, x: 94, fromTop: 87)
        try await checkHighlight(.noiseCancellation, name: "switchback")
        let deadline = ContinuousClock.now + .seconds(3)
        while tool.pending != nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(tool.pending == nil)
        #expect(tool.device?.mode == .noiseCancellation)
        #expect(fixture.headphones.writes.withLock { $0 } == [.transparency, .noiseCancellation])
        #expect(panel.frame == initialFrame)
    }

    @Test("Menu bar opens a key panel with real AppKit views, menu commands and isolated test headphones")
    func panelFlow() async throws {
        _ = NSApplication.shared
        let fixture = ToolFixture()
        fixture.defaults.set(false, forKey: ToolID.keepAwake.preference)
        fixture.defaults.set(false, forKey: ToolID.systemMonitor.preference)
        let root = CompositionRoot(defaults: fixture.defaults, listeningModesFactory: fixture.makeTool)
        let tools = root.tools
        let localized = root.preferences.language
        let status = root.statusItemController
        let controller = root.panelController
        defer {
            root.shutdown()
            fixture.cleanup()
        }
        let button = try #require(status.button)
        #expect(button.image?.isTemplate == true)
        let action = try #require(button.action)
        let handled = button.sendAction(action, to: button.target)
        #expect(handled)
        try await settle()
        let visiblePanel = NSApp.windows.compactMap { $0 as? WorkbenchPanel }.first(where: \.isVisible)
        let panel = try #require(visiblePanel)
        let visible = try #require(panel.screen?.visibleFrame)
        #expect(visible.contains(panel.frame))
        #expect(panel.frame.maxY > visible.maxY - 40)
        #expect(controller.isVisible)
        let tool = try #require(tools.listeningModes)
        #expect(tool.device?.mode == .noiseCancellation)
        try snapshot(panel, name: "connected")
        panel.appearance = NSAppearance(named: .darkAqua)
        try await settle()
        try snapshot(panel, name: "dark")
        panel.appearance = NSAppearance(named: .aqua)

        try click(in: panel, x: 262, fromTop: 87)
        try await settle()
        #expect(tool.device?.mode == .transparency)
        try click(in: panel, x: 94, fromTop: 87)
        try await settle()
        #expect(tool.device?.mode == .noiseCancellation)
        let menu = status.makeMenu()
        let noise = try #require(menu.item(withTitle: localized(ListeningCommand.noiseCancellation.titleKey)))
        let transparency = try #require(menu.item(withTitle: localized(ListeningCommand.transparency.titleKey)))
        #expect(noise.state == .on)
        #expect(transparency.isEnabled)
        menu.performActionForItem(at: menu.index(of: transparency))
        try await settle()
        #expect(tool.device?.mode == .transparency)
        try snapshot(panel, name: "transparency")
        try click(in: panel, x: 309, fromTop: 34)
        try await settle()
        let settings = try #require(root.settingsController?.window)
        #expect(settings.isVisible)
        #expect(!controller.isVisible)
        #expect(!tools.panelVisible)
        #expect(settings.styleMask.contains(.titled))
        #expect(settings.level == .normal)
        #expect(tool.shortcuts.saved == .defaultToggle)
        #expect(fixture.keys.actions.count == 1)

        let settingsItem = try #require(menu.item(withTitle: localized("Settings") + "…"))
        #expect(settingsItem.keyEquivalent == ",")
        menu.performActionForItem(at: menu.index(of: settingsItem))
        try await settle()
        #expect(root.settingsController?.window === settings)
        try snapshot(settings, name: "settings")
        #expect(settings.styleMask.contains(.resizable))
        #expect(root.settingsController?.session.selection == .shortcuts)
        try click(in: settings, x: 638, fromTop: 158)
        try await settle()
        try snapshot(settings, name: "recording")
        #expect(tool.shortcuts.recording)
        try sendKey(kVK_ANSI_T, flags: [.control, .command], in: settings)
        try await settle()
        #expect(tool.shortcuts.saved?.label(in: .english) == "⌃⌘T")
        try snapshot(settings, name: "bound")
        tool.shortcuts.beginRecording()
        try sendKey(kVK_Escape, flags: [], in: settings)
        try await settle()
        #expect(!tool.shortcuts.recording)
        #expect(settings.isVisible)
        try sendKey(kVK_Escape, flags: [], in: settings)
        try await settle()
        #expect(!settings.isVisible)
        #expect(fixture.keys.actions.count == 1)

        root.openPanel()
        try await settle()
        try click(in: panel, x: 248, fromTop: panel.frame.height - 21)
        try await settle()
        #expect(!controller.isVisible)
        #expect(settings.isVisible)
        #expect(root.settingsController?.window === settings)
        #expect(root.settingsController?.session.selection == .general)
        try click(in: settings, x: 85, fromTop: 264)
        try await settle()
        #expect(root.settingsController?.session.selection == .tool(.listeningModes))
        tool.shortcuts.beginRecording()
        root.closeFrontWindow()
        try await settle()
        #expect(!settings.isVisible)
        #expect(!tool.shortcuts.recording)
        #expect(fixture.keys.actions.count == 1)
        #expect(tool.shortcuts.saved?.label(in: .english) == "⌃⌘T")

        menu.performActionForItem(at: menu.index(of: settingsItem))
        try await settle()
        #expect(settings.isVisible && root.settingsController?.window === settings)
        #expect(root.settingsController?.session.selection == .general)
        try click(in: settings, x: 85, fromTop: 264)
        try await settle()
        #expect(root.settingsController?.session.selection == .tool(.listeningModes))
        try snapshot(settings, name: "detail")
        try click(in: settings, x: 686, fromTop: 252)
        try await settle()
        #expect(tools.isEmpty)
        #expect(fixture.keys.actions.isEmpty)
        #expect(status.makeMenu().item(withTitle: localized(ListeningCommand.noiseCancellation.titleKey)) == nil)
        try snapshot(settings, name: "disabled")
        root.openPanel()
        try await settle()
        try snapshot(panel, name: "empty")
        try click(in: panel, x: 248, fromTop: panel.frame.height - 21)
        try await settle()
        #expect(settings.isVisible)
        #expect(tools.isEmpty)
        #expect(root.settingsController?.session.selection == .tool(.listeningModes))
        try click(in: settings, x: 85, fromTop: 149)
        try await settle()
        #expect(root.settingsController?.session.selection == .catalog)
        try snapshot(settings, name: "catalog")
        try click(in: settings, x: 654, fromTop: 160)
        try await settle()
        #expect(tools.listeningModes?.shortcuts.saved?.label(in: .english) == "⌃⌘T")
        #expect(fixture.keys.actions.count == 1)
        root.closeFrontWindow()
        root.openPanel()
        try await settle()
        try snapshot(panel, name: "solo")
        fixture.headphones.mode.withLock { $0 = nil }
        tools.listeningModes?.refresh()
        try await settle()
        try snapshot(panel, name: "disconnected")
        let disconnected = status.makeMenu()
        #expect(disconnected.item(withTitle: localized(ListeningError.selectHeadphones.messageKey))?.isEnabled == false)
        #expect(disconnected.item(withTitle: localized(ListeningCommand.noiseCancellation.titleKey)) == nil)
        #expect(disconnected.item(withTitle: localized(ListeningCommand.transparency.titleKey)) == nil)
        let expected = [localized("Close Noon"), localized("Settings") + "…", localized("Quit Noon")]
        let actions = disconnected.items.filter { $0.action != nil && $0.isEnabled }.map(\.title)
        #expect(actions == expected)
        fixture.headphones.issue.withLock { $0 = .selectOutput }
        let awaitingSelection = status.makeMenu()
        #expect(awaitingSelection.item(withTitle: localized(ListeningError.selectOutput.messageKey))?.isEnabled == false)
        #expect(awaitingSelection.item(withTitle: localized(ListeningCommand.transparency.titleKey)) == nil)
        try sendKey(kVK_Escape, flags: [], in: panel)
        try await settle()
        let closed = !controller.isVisible && !tools.panelVisible
        #expect(closed)
    }

    @Test("General remains usable with every tool disabled and keeps the same settings window")
    func generalSettings() async throws {
        _ = NSApplication.shared
        let fixture = ToolFixture()
        fixture.defaults.set(false, forKey: ToolID.keepAwake.preference)
        fixture.defaults.set(false, forKey: ToolID.systemMonitor.preference)
        let loginItem = TestLoginItem()
        let root = CompositionRoot(
            defaults: fixture.defaults, loginItem: loginItem, listeningModesFactory: fixture.makeTool
        )
        defer {
            root.shutdown()
            fixture.cleanup()
        }
        root.tools.setEnabled(false, for: .listeningModes)
        root.preferences.languageOverride = .english
        let menu = root.statusItemController.makeMenu()
        let item = try #require(menu.item(withTitle: "Settings…"))
        menu.performActionForItem(at: menu.index(of: item))
        try await settle()
        let controller = try #require(root.settingsController)
        let window = try #require(controller.window)
        #expect(controller.session.selection == .general)
        window.setContentSize(window.contentMinSize)
        try await settle()
        try snapshot(window, name: "general-minimum-en")

        try click(in: window, x: 580, fromTop: 116)
        try await settle()
        #expect(loginItem.writes == [true])
        root.preferences.languageOverride = .simplifiedChinese
        try click(in: window, x: 550, fromTop: 282)
        try await settle()
        #expect(root.preferences.theme == .dark)
        #expect(root.preferences.launchAtLogin.isEnabled)
        #expect(AppPreferences(defaults: fixture.defaults).theme == .dark)
        #expect(root.preferences.language == .simplifiedChinese)
        #expect(window.title == "Noon 设置")
        #expect(controller.session.selection == .general)
        #expect(root.tools.isEmpty && fixture.keys.actions.isEmpty)
        try snapshot(window, name: "general-minimum-zh")
        root.closeFrontWindow()
        root.openPanel()
        try await settle()
        let visible = NSApp.windows.compactMap { $0 as? WorkbenchPanel }.first(where: \.isVisible)
        let panel = try #require(visible)
        try snapshot(panel, name: "localized-empty")
        loginItem.status = .notRegistered
        root.openSettings()
        try await settle()
        #expect(!root.preferences.launchAtLogin.isEnabled && loginItem.writes == [true])
        #expect(root.settingsController?.window === window)
        #expect(window.contentView?.bounds.size == window.contentMinSize)
        root.tools.setEnabled(true, for: .listeningModes)
        let tool = try #require(root.tools.listeningModes)
        let firstToken = try #require(fixture.keys.actions.keys.first)
        let chinese = root.statusItemController.makeMenu()
        #expect(chinese.item(withTitle: "降噪") != nil)
        root.preferences.languageOverride = .english
        #expect(root.statusItemController.makeMenu().item(withTitle: "Noise Cancellation") != nil)
        #expect(fixture.keys.actions.keys.first == firstToken)
        #expect(root.tools.listeningModes === tool)
        #expect(fixture.headphones.writes.withLock { $0.isEmpty })
    }

    @Test("A long catalog scrolls independently, keeps navigation reachable and reuses the same settings window")
    func largerCatalog() async throws {
        _ = NSApplication.shared
        let fixture = ToolFixture()
        let extras = (1...20).map { number in
            let id = ToolID(rawValue: "test-\(number)")
            return ToolRegistration(
                id: id, titleKey: "Test \(number)", symbol: "\(number).circle", summaryKey: "Fixture \(number)",
                shortcutTitleKey: number.isMultiple(of: 2) ? "Test action \(number)" : nil,
                make: {
                    let binding = number.isMultiple(of: 2)
                        ? ShortcutBindings(defaults: fixture.defaults, registry: fixture.keys, toolID: id) : nil
                    return SampleTool(number: number, binding: binding)
                }
            )
        }
        let tools = ToolRuntime(defaults: fixture.defaults, catalog: [.listeningModes(fixture.makeTool)] + extras)
        let preferences = AppPreferences(defaults: fixture.defaults)
        let controller = WorkbenchPanelController(tools: tools, preferences: preferences, activationHandoff: ActivationHandoff())
        let settings = SettingsWindowController(tools: tools, preferences: preferences)
        defer {
            controller.dismiss(restorePreviousApp: false)
            settings.close()
            tools.shutdown()
            fixture.cleanup()
        }
        #expect(tools.enabled.count == 21)
        #expect(tools.bindings.count == 11)
        #expect(fixture.keys.actions.count == 1)
        controller.show(anchoredTo: nil)
        // A cold icon catalog can render after the simulated route has already changed.
        let deadline = ContinuousClock.now + .seconds(3)
        while (tools.listeningModes?.output == nil || (controller.visibleFrame?.height ?? 0) < 200)
                && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        let visiblePanel = NSApp.windows.compactMap { $0 as? WorkbenchPanel }.first(where: \.isVisible)
        let panel = try #require(visiblePanel)
        #expect(panel.frame.height == 209)
        let first = try #require(tools.tool(extras[0].id) as? SampleTool)
        #expect(!first.visible)
        #expect(controller.session.current?.id == .listeningModes)
        #expect(tools.listeningModes?.output != nil)
        let top = panel.frame.maxY
        try snapshot(panel, name: "catalog-picker")
        try click(in: panel, x: 76, fromTop: 25)
        try await settle()
        #expect(controller.session.current?.id == extras[0].id)
        #expect(first.visible)
        #expect(panel.frame.height == 153)
        #expect(tools.listeningModes?.output == nil)
        #expect(panel.frame.maxY == top)
        try sendKey(kVK_Tab, flags: .control, in: panel)
        #expect(controller.session.current?.id == extras[1].id)
        try sendKey(kVK_Tab, flags: [.control, .shift], in: panel)
        #expect(controller.session.current?.id == extras[0].id)
        let last = try #require(extras.last)
        try click(in: panel, x: 311, fromTop: 26)
        try await settle()
        let directory = try #require(controller.session.directory)
        #expect(!first.visible)
        #expect(directory.entries.count == 21)
        #expect(panel.frame.maxY == top)
        try snapshot(panel, name: "catalog-all")
        try sendKey(kVK_UpArrow, flags: [], in: panel)
        #expect(directory.highlighted == last.id)
        try await settle()
        try snapshot(panel, name: "catalog-scrolled")
        directory.query = "test 20"
        try await settle()
        #expect(directory.entries.map(\.id) == [last.id])
        try snapshot(panel, name: "catalog-search")
        try sendKey(kVK_Return, flags: [], in: panel)
        try await settle()
        #expect(controller.session.directory == nil)
        #expect(!first.visible)
        #expect(controller.session.current?.id == last.id)
        try snapshot(panel, name: "catalog-picker-end")
        try sendKey(kVK_Tab, flags: .control, in: panel)
        #expect(controller.session.current?.id == .listeningModes)
        try sendKey(kVK_Tab, flags: [.control, .shift], in: panel)
        #expect(controller.session.current?.id == last.id)
        tools.setEnabled(false, for: last.id)
        try await settle()
        #expect(controller.session.current?.id == .listeningModes)
        #expect(tools.listeningModes?.output != nil)
        #expect(panel.frame.height == 209)
        #expect(panel.frame.maxY == top)
        controller.dismiss(restorePreviousApp: false)
        tools.setEnabled(true, for: last.id)

        settings.show(.catalog)
        let window = try #require(settings.window)
        window.setContentSize(window.contentMinSize)
        try await settle()
        #expect(window.contentView?.bounds.size == window.contentMinSize)
        try snapshot(window, name: "catalog-minimum")
        try click(in: window, x: 490, fromTop: 159)
        try await settle()
        #expect(!tools.favorites.contains { $0.id == .listeningModes })
        try click(in: window, x: 490, fromTop: 159)
        try await settle()
        #expect(tools.favorites.last?.id == .listeningModes)
        settings.show(.tool(last.id))
        try await settle()
        #expect(settings.session.selection == .tool(last.id))
        try snapshot(window, name: "catalog-last")
        window.miniaturize(nil)
        try await settle()
        #expect(window.isMiniaturized)
        settings.show()
        try await settle()
        #expect(!window.isMiniaturized && window.isVisible)
        #expect(settings.session.selection == .tool(last.id))
        let binding = try #require(tools.tool(last.id)?.shortcutBindings)
        settings.session.record(binding)
        #expect(binding.recording)
        try click(in: window, x: 87, fromTop: 186)
        try await settle()
        #expect(settings.session.selection == .shortcuts)
        #expect(!binding.recording)
        try snapshot(window, name: "catalog-shortcuts")
        // The selected tool was revealed in the list without scrolling the top-level navigation away.
        try click(in: window, x: 87, fromTop: window.frame.height - 20)
        try await settle()
        #expect(settings.session.selection == .tool(last.id))
        try click(in: window, x: 87, fromTop: 149)
        try await settle()
        #expect(settings.session.selection == .catalog)
        #expect(settings.window === window)
        #expect(tools.enabled.count == 21)
        #expect(fixture.keys.actions.count == 1)
    }

    @Test("macOS records only the requested power assertions and releases them on expiry and unload")
    func idleSleep() async throws {
        _ = NSApplication.shared
        let f = ToolFixture()
        let registry = TrackedHotKeys()
        let tool = KeepAwakeTool(defaults: f.defaults, registry: registry)
        defer {
            tool.stop()
            f.cleanup()
        }
        func assertions() throws -> [String] {
            let command = Process()
            command.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            command.arguments = ["-g", "assertions"]
            let output = Pipe()
            command.standardOutput = output
            try command.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            command.waitUntilExit()
            #expect(command.terminationStatus == 0)
            let pid = ProcessInfo.processInfo.processIdentifier
            return String(decoding: data, as: UTF8.self).components(separatedBy: "\n")
                .filter { $0.contains("pid \(pid)(") && $0.contains("Noon Keep Awake") }
        }
        tool.start()
        #expect(try assertions().isEmpty)
        #expect(tool.shortcuts.saved == .defaultKeepAwake)
        if tool.shortcuts.failed {
            tool.shortcuts.bind(KeyChord(keyCode: UInt32(kVK_ANSI_K), modifiers: KeyChord.modifierMask))
        }
        let token = try #require(registry.token)
        print("NOON: Keep Awake Carbon shortcut", tool.shortcuts.saved?.label(in: .english) ?? "")
        try dispatch(kEventHotKeyPressed, token: token)
        try dispatch(kEventHotKeyReleased, token: token)
        try await settle()
        let system = try assertions()
        #expect(system.count == 1 && system.first?.contains("PreventUserIdleSystemSleep") == true)
        tool.setKeepDisplayOn(true)
        try await settle()
        let both = try assertions()
        #expect(both.count == 2)
        #expect(both.contains { $0.contains("PreventUserIdleDisplaySleep") })
        tool.setKeepDisplayOn(false)
        try await settle()
        #expect(try assertions().count == 1)
        tool.activate(until: Date().addingTimeInterval(1.2))
        try await Task.sleep(for: .milliseconds(1550))
        #expect(try assertions().isEmpty)
        #expect(!tool.isEngaged)
        tool.choose(.indefinite)
        try await settle()
        #expect(try assertions().count == 1)
        tool.startOnLaunch = true
        tool.defaultDuration = .fifteen
        tool.stop()
        try await settle()
        #expect(try assertions().isEmpty)
        #expect(registry.token == nil)

        let nextLaunch = ToolRuntime(defaults: f.defaults, catalog: [.keepAwake {
            KeepAwakeTool(defaults: f.defaults, registry: f.keys)
        }])
        defer { nextLaunch.shutdown() }
        #expect(try assertions().isEmpty)
        nextLaunch.applicationDidLaunch()
        try await settle()
        #expect(nextLaunch.keepAwake?.session?.duration == .fifteen)
        #expect(try assertions().count == 1)
        nextLaunch.setEnabled(false, for: .keepAwake)
        nextLaunch.setEnabled(true, for: .keepAwake)
        try await settle()
        #expect(try assertions().isEmpty)
    }

    @Test("Production menu reads local metrics and refreshes audio on return")
    func productionPanel() async throws {
        _ = NSApplication.shared
        let fixture = ToolFixture()
        let root = CompositionRoot(defaults: fixture.defaults)
        let localized = root.preferences.language
        defer {
            root.panelController.dismiss(restorePreviousApp: true)
            root.shutdown()
            fixture.cleanup()
        }
        let statusButton = try #require(root.statusItemController.button)
        let action = try #require(statusButton.action)
        #expect(statusButton.sendAction(action, to: statusButton.target))
        #expect(root.tools.catalog.map(\.id) == [.listeningModes, .keepAwake, .systemMonitor])
        try await settle()
        let visiblePanel = NSApp.windows.compactMap { $0 as? WorkbenchPanel }.first(where: \.isVisible)
        let panel = try #require(visiblePanel)
        let audio = try #require(root.tools.listeningModes)
        let output = try #require(audio.output)
        switch output {
        case let .failure(reason):
            print("NOON: system audio unavailable", reason)
            let menu = root.statusItemController.makeMenu()
            #expect(menu.item(withTitle: localized(ListeningCommand.transparency.titleKey)) == nil)
            #expect(menu.item(withTitle: localized(reason.messageKey))?.isEnabled == false)
            try snapshot(panel, name: "system")
        case let .success(device):
            print("NOON: system mode", device.mode, "writable", device.isWritable)
            #expect(audio.menuStatus().device?.id == device.id)
        }
        #expect(audio.shortcuts.saved == .defaultToggle)
        let monitor = try #require(root.tools.systemMonitor)
        #expect(!monitor.isSampling)
        try click(in: panel, x: 216, fromTop: 26)
        for _ in 0..<60 where monitor.history.entries.count < 2 {
            try await Task.sleep(for: .milliseconds(50))
        }
        let sample = try #require(monitor.history.latest)
        #expect(monitor.history.entries.first?.sample.cpu == nil)
        #expect(sample.cpu != nil)
        #expect(sample.memory?.total == ProcessInfo.processInfo.physicalMemory)
        #expect(sample.uptime > 0)
        print("NOON: local system reading", sample)
        try snapshot(panel, name: "system-monitor")
        try click(in: panel, x: 54, fromTop: 26)
        try await settle()
        #expect(!monitor.isSampling)
        #expect(audio.output != nil)
        root.panelController.dismiss(restorePreviousApp: false)
        #expect(audio.output == nil)
        root.openPanel()
        try await settle()
        #expect(root.panelController.isVisible)
        #expect(audio.output != nil)
    }

    @Test("Settings restores the real hotkey on close, and termination releases it for another process")
    func settingsHotKeyLifecycle() async throws {
        _ = NSApplication.shared
        let initialMenu = NSApp.mainMenu
        let fixture = ToolFixture()
        fixture.defaults.set(false, forKey: ToolID.keepAwake.preference)
        fixture.defaults.set(false, forKey: ToolID.systemMonitor.preference)
        let chord = KeyChord(keyCode: UInt32(kVK_ANSI_K), modifiers: KeyChord.modifierMask)
        let preferences = fixture.bindings()
        preferences.start {}
        preferences.bind(chord)
        preferences.stop()

        let registry = TrackedHotKeys()
        let root = CompositionRoot(defaults: fixture.defaults) {
            let bindings = ShortcutBindings(defaults: fixture.defaults, registry: registry)
            return ListeningModesTool(hardware: fixture.headphones, shortcuts: bindings, observation: nil)
        }
        let delegate = AppDelegate()
        delegate.start(with: root)
        defer {
            root.shutdown()
            NSApp.mainMenu = initialMenu
            fixture.cleanup()
        }
        let bindings = try #require(root.tools.listeningModes?.shortcuts)
        #expect(bindings.saved == chord)
        let initial = try #require(registry.token)
        root.openSettings()
        try await settle()
        bindings.beginRecording()
        #expect(registry.token == nil)
        root.closeFrontWindow()
        try await settle()
        #expect(!bindings.recording)
        #expect(bindings.saved == chord)
        let resumed = try #require(registry.token)
        #expect(resumed != initial)
        delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
        #expect(registry.token == nil)
        #expect(root.tools.isEmpty)
        let released = try #require(GlobalHotKeys.shared.register(chord) {})
        GlobalHotKeys.shared.unregister(released)
        #expect(fixture.headphones.writes.withLock { $0.isEmpty })
    }

    @Test("A registered Carbon event reaches the tool and displays nonactivating feedback with the panel closed")
    func shortcutFlow() async throws {
        _ = NSApplication.shared
        let fixture = ToolFixture()
        let registry = TrackedHotKeys()
        let bindings = ShortcutBindings(defaults: fixture.defaults, registry: registry)
        let tool = ListeningModesTool(hardware: fixture.headphones, shortcuts: bindings, observation: nil)
        let localized = AppLanguage.matching(Locale.preferredLanguages)
        let hud = ToolHUD()
        tool.onResult = { _, result in hud.show(result, language: localized) }
        tool.start()
        defer {
            hud.hide()
            tool.stop()
            fixture.cleanup()
        }
        #expect(bindings.saved == .defaultToggle)
        if bindings.failed {
            // A running copy of Noon may already own the default chord.
            print("NOON: default shortcut is in use, testing conflict recovery")
            bindings.bind(KeyChord(keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(controlKey | optionKey | shiftKey | cmdKey)))
        } else {
            print("NOON: Carbon registered the default shortcut", KeyChord.defaultToggle.label(in: .english))
        }
        let first = try #require(registry.token)
        let keyWindow = NSApp.keyWindow
        try dispatch(kEventHotKeyPressed, token: first)
        try dispatch(kEventHotKeyReleased, token: first)
        for _ in 0..<120 {
            if tool.pending == nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(tool.pending == nil)
        #expect(fixture.headphones.writes.withLock { $0 } == [.transparency])
        let feedback = NSApp.windows.first {
            $0.isVisible && $0.styleMask.contains(.nonactivatingPanel) && $0.ignoresMouseEvents && $0.level == .statusBar
        }
        let panel = try #require(feedback)
        let unchanged = keyWindow === NSApp.keyWindow
        #expect(unchanged)
        #expect(!panel.isKeyWindow)
        #expect(panel.accessibilityLabel() == localized(ListeningMode.transparency.titleKey))
        let dismissalDeadline = ContinuousClock.now + .seconds(3)
        while panel.isVisible && ContinuousClock.now < dismissalDeadline {
            try await Task.sleep(for: .milliseconds(40))
        }
        #expect(!panel.isVisible)
        fixture.headphones.mode.withLock { $0 = nil }
        try dispatch(kEventHotKeyPressed, token: first)
        try dispatch(kEventHotKeyReleased, token: first)
        try await settle()
        let guidance = try #require(NSApp.windows.first {
            $0.isVisible && $0.styleMask.contains(.nonactivatingPanel) && $0.ignoresMouseEvents && $0.level == .statusBar
        })
        #expect(guidance.accessibilityLabel() == localized(ListeningError.selectHeadphones.messageKey))
        #expect(!guidance.isKeyWindow)
        #expect(fixture.headphones.writes.withLock { $0 } == [.transparency])
        tool.stop()
        #expect(registry.token == nil)
    }

    private func click(in window: NSWindow, x: CGFloat, fromTop: CGFloat) throws {
        let location = CGPoint(x: x, y: window.frame.height - fromTop)
        let events = try [NSEvent.EventType.leftMouseDown, .leftMouseUp].map { kind in
            try #require(NSEvent.mouseEvent(
                with: kind, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1
            ))
        }
        for event in events { window.sendEvent(event) }
    }

    private func dispatch(_ kind: Int, token: UInt32) throws {
        var event: EventRef?
        let status = CreateEvent(
            nil, OSType(kEventClassKeyboard), UInt32(kind), GetCurrentEventTime(),
            EventAttributes(kEventAttributeNone), &event
        )
        #expect(status == noErr)
        let keyEvent = try #require(event)
        defer { ReleaseEvent(keyEvent) }
        var identifier = EventHotKeyID(signature: GlobalHotKeys.signature, id: token)
        let result = SetEventParameter(
            keyEvent, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
            MemoryLayout<EventHotKeyID>.size, &identifier
        )
        #expect(result == noErr)
        #expect(SendEventToEventTarget(keyEvent, GetApplicationEventTarget()) == noErr)
    }

    private func sendKey(_ code: Int, flags: NSEvent.ModifierFlags, in window: NSWindow) throws {
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: UInt16(code)
        ))
        NSApplication.shared.sendEvent(event)
    }

    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(250))
    }

    @discardableResult
    private func snapshot(_ window: NSWindow, name: String) throws -> NSBitmapImageRep {
        let view = try #require(window.contentView)
        view.layoutSubtreeIfNeeded()
        #expect(view.bounds.width == window.contentRect(forFrameRect: window.frame).width)
        #expect(view.bounds.height == window.contentRect(forFrameRect: window.frame).height)
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let path = ProcessInfo.processInfo.environment["NOON_PREVIEW_DIR"] else { return bitmap }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: folder.appendingPathComponent(name + ".png"))
        return bitmap
    }
}
