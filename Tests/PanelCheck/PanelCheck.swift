// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit
import NoonCore
@testable import NoonApp

@main
@MainActor
final class PanelCheck: NSObject, NSApplicationDelegate {
    private let appDelegate = AppDelegate()
    private var failures = 0
    private var verifyQuit: (() -> Bool)?
    private var optionIndex = 0
    private var optionCount = 0

    @objc private func chooseOption(_ notification: Notification) {
        guard let menu = notification.object as? NSMenu else { return }
        DispatchQueue.main.async {
            if menu.numberOfItems == self.optionCount {
                menu.performActionForItem(at: self.optionIndex)
            }
            menu.cancelTrackingWithoutAnimation()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        appDelegate.applicationWillTerminate(notification)
        guard let verifyQuit, verifyQuit(), failures == 0 else { exit(1) }
        print("PASS quit closed the application and freed all bindings")
    }

    static func main() {
        let application = NSApplication.shared
        let delegate = PanelCheck()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        appDelegate.applicationWillFinishLaunching(notification)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 75) { exit(2) }
        Task {
            do {
                try await checkNavigation()
                exit(failures == 0 ? 0 : 1)
            } catch {
                print("Panel check failed", error)
                exit(1)
            }
        }
    }

    private func checkNavigation() async throws {
        let fixture = ToolFixture()
        fixture.headphones.mode.withLock { $0 = nil }
        let loginItem = TestLoginItem()
        let root = CompositionRoot(defaults: fixture.defaults, loginItem: loginItem, hotKeys: fixture.keys) {
            ListeningModesTool(hardware: fixture.headphones, shortcuts: fixture.bindings(), observation: nil)
        }
        appDelegate.start(with: root)
        guard root.preferences.theme == .system, NSApp.appearance == nil else { throw CheckFailed.appearance }
        root.preferences.theme = .dark
        let controller = root.panelController
        defer {
            controller.dismiss(restorePreviousApp: true)
            root.shutdown()
            fixture.cleanup()
        }
        try await settle()
        guard let button = root.statusItemController.button, button.window != nil else {
            throw CheckFailed.missingStatusItem
        }
        func clickMenuBar() {
            guard let bar = button.window else { return }
            // Exercise the same activation path as a click from another app.
            let center = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
            click(bar, x: center.x, fromTop: bar.frame.height - center.y)
        }
        clickMenuBar()
        try await settle()
        guard let panel = NSApp.windows.compactMap({ $0 as? WorkbenchPanel }).first(where: \.isVisible)
        else { throw CheckFailed.missingPanel }
        if !controller.openedOverFullScreen {
            guard NSApp.isActive, panel.isKeyWindow else { throw CheckFailed.navigation }
            print("PASS status item click activated Noon and focused the panel")

            func checkCloseAndReopen() async throws {
                try await settle()
                guard !panel.isVisible, !root.tools.panelVisible, !root.statusItemController.isPanelVisible
                else { throw CheckFailed.statusItemToggle }

                clickMenuBar()
                try await waitUntil { panel.isKeyWindow && root.tools.panelVisible }
            }

            // Either automatic dismissal can run before the queued status action.
            clickMenuBar()
            panel.resignKey()
            try await checkCloseAndReopen()
            clickMenuBar()
            controller.handleOutsideInteraction(at: NSPoint(x: panel.frame.midX, y: panel.frame.minY - 10))
            try await checkCloseAndReopen()

            // A forwarded action can have a different event window from its sender.
            do {
                var forwarded = false
                let monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
                    guard event.windowNumber == panel.windowNumber, let action = button.action else { return event }
                    forwarded = button.sendAction(action, to: button.target)
                    return nil
                }
                defer { if let monitor { NSEvent.removeMonitor(monitor) } }
                click(panel, x: 10, fromTop: 10)
                panel.resignKey()
                try await checkCloseAndReopen()
                guard forwarded else { throw CheckFailed.missingStatusItem }
            }

            // The system may deliver a new mouse-down timestamp when forwarding the same press.
            guard let anchor = button.window?.frame else { throw CheckFailed.missingStatusItem }
            controller.handleOutsideInteraction(at: NSPoint(x: anchor.midX, y: anchor.midY))
            try await Task.sleep(for: .milliseconds(36))
            clickMenuBar()
            try await checkCloseAndReopen()

            // A new press after a separate focus loss must still open the panel immediately.
            panel.resignKey()
            clickMenuBar()
            try await settle()
            guard panel.isVisible, panel.isKeyWindow, root.tools.panelVisible else { throw CheckFailed.reopen }
            print("PASS a queued status click closes once and a fresh click reopens immediately")
        }
        let top = panel.frame.maxY
        guard let screen = panel.screen, top > screen.visibleFrame.maxY - 65 else { throw CheckFailed.navigation }
        try await checkMonitor(root, panel: panel, top: top, reopen: clickMenuBar)
        try await checkKeepAwake(root, fixture: fixture, panel: panel, top: top, reopen: clickMenuBar)
        guard root.tools.listeningModes?.shortcuts.saved == .defaultToggle, fixture.keys.actions.count == 1 else {
            throw CheckFailed.recording
        }
        try await check(panel, name: "home", top: top)
        try await checkMenuOwnership(false)
        fixture.keys.press(.defaultToggle)
        try await settle()
        try await checkFeedback(root.preferences.language(ListeningError.selectHeadphones.messageKey), name: "first-launch-hud", avoiding: panel.frame)
        func clickSettings() {
            click(panel, x: 248, fromTop: panel.frame.height - 21)
        }
        clickSettings()
        try await settle()
        guard let settings = root.settingsController?.window, settings.isVisible,
              !controller.isVisible, !root.tools.panelVisible, settings.styleMask.contains(.titled),
              settings.level == .normal else { throw CheckFailed.navigation }
        let settingsTop = settings.frame.maxY
        func clickSetting(_ x: CGFloat, _ y: CGFloat) {
            click(settings, x: x, fromTop: y)
        }
        guard let session = root.settingsController?.session,
              session.selection == .general else { throw CheckFailed.navigation }
        let preferences = root.preferences
        func choose(_ index: Int, count: Int, y: CGFloat, changed: () -> Bool) async throws {
            optionIndex = index
            optionCount = count
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(chooseOption(_:)),
                               name: NSMenu.didBeginTrackingNotification, object: nil)
            defer { center.removeObserver(self, name: NSMenu.didBeginTrackingNotification, object: nil) }
            clickSetting(655, y)
            // Let AppKit finish dismissing the pop-up before capturing the window.
            try await waitUntil(changed)
            try await settle()
        }
        func chooseLanguage(_ language: AppLanguage?) async throws {
            let choices = [nil] + AppLanguage.allCases
            guard let index = choices.firstIndex(of: language) else { throw CheckFailed.language }
            try await choose(index, count: choices.count, y: 193) { preferences.languageOverride == language }
        }
        let systemLanguage = preferences.systemLanguage
        let originalFrame = settings.frame
        let registration = fixture.keys.actions.keys.first
        func verifyAppearance(_ theme: AppTheme) throws {
            let target = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
            guard preferences.theme == theme,
                  AppPreferences(defaults: fixture.defaults).theme == theme,
                  NSApp.appearance?.name == theme.appearance?.name,
                  settings.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == target,
                  panel.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == target else {
                throw CheckFailed.appearance
            }
        }
        guard preferences.languageOverride == nil else { throw CheckFailed.language }
        // Let the first macOS window-opening animation finish before measuring the edges.
        try await settle()
        try await checkMenuOwnership(true)
        try await check(settings, name: "general", top: settingsTop)
        let login = preferences.launchAtLogin
        guard !login.isEnabled, loginItem.writes.isEmpty else { throw CheckFailed.login }
        clickSetting(686, 131)
        try await settle()
        guard login.isEnabled, loginItem.writes == [true] else { throw CheckFailed.login }
        try await chooseLanguage(.english)
        guard preferences.languageOverride == .english, settings.title == "Noon Settings",
              NSApp.mainMenu?.items.first?.submenu?.item(withTitle: "Settings…") != nil,
              NSApp.mainMenu?.items.first?.submenu?.item(withTitle: "About Noon") != nil,
              NSApp.mainMenu?.item(withTitle: "Edit")?.submenu?.item(withTitle: "Copy") != nil,
              NSApp.windowsMenu?.title == "Window", NSApp.windowsMenu?.item(withTitle: "Minimize") != nil,
              root.statusItemController.makeMenu().item(withTitle: "Listening Modes") != nil else {
            throw CheckFailed.language
        }
        try await check(settings, name: "general-en", top: settingsTop)
        clickSetting(470, 325)
        try await settle()
        try verifyAppearance(.light)
        try await check(settings, name: "general-en-light", top: settingsTop)
        try await chooseLanguage(.simplifiedChinese)
        guard preferences.languageOverride == .simplifiedChinese, settings.title == "Noon 设置",
              NSApp.mainMenu?.items.first?.submenu?.item(withTitle: "设置…") != nil,
              NSApp.mainMenu?.items.first?.submenu?.item(withTitle: "关于 Noon") != nil,
              NSApp.mainMenu?.item(withTitle: "编辑")?.submenu?.item(withTitle: "拷贝") != nil,
              NSApp.windowsMenu?.title == "窗口", NSApp.windowsMenu?.item(withTitle: "最小化") != nil,
              root.statusItemController.makeMenu().item(withTitle: "聆听模式") != nil,
              AppPreferences(defaults: fixture.defaults).language == .simplifiedChinese else {
            throw CheckFailed.language
        }
        try await check(settings, name: "general-zh-light", top: settingsTop)
        try verifyAppearance(.light)
        clickSetting(300, 325)
        try await settle()
        try verifyAppearance(.system)
        try await check(settings, name: "general-system", top: settingsTop)
        clickSetting(640, 325)
        try await settle()
        try verifyAppearance(.dark)
        print("PASS live system, light and dark appearance, independent language selection and persistence")
        try await check(settings, name: "general-zh", top: settingsTop)
        guard login.isEnabled, loginItem.writes == [true] else { throw CheckFailed.login }
        clickSetting(686, 131)
        try await settle()
        guard !login.isEnabled, loginItem.writes == [true, false] else { throw CheckFailed.login }
        loginItem.change = { _ in throw CocoaError(.fileWriteNoPermission) }
        clickSetting(686, 131)
        try await settle()
        guard !login.isEnabled, login.failed else { throw CheckFailed.login }
        try await check(settings, name: "general-login-failed", top: settingsTop)
        loginItem.change = nil
        loginItem.status = .requiresApproval
        login.refresh()
        try await settle()
        try await check(settings, name: "general-approval", top: settingsTop)
        clickSetting(657, 131)
        try await settle()
        guard loginItem.settingsOpened, loginItem.writes == [true, false, true] else { throw CheckFailed.login }
        loginItem.status = .notRegistered
        login.refresh()
        print("PASS login switch, approval action and independent theme and language")
        fixture.keys.press(.defaultToggle)
        try await settle()
        try await checkFeedback("请先连接支持降噪的耳机", name: "language-hud")
        try await chooseLanguage(nil)
        guard preferences.languageOverride == nil, preferences.language == systemLanguage,
              AppPreferences(defaults: fixture.defaults).languageOverride == nil,
              settings.frame == originalFrame, root.settingsController?.window === settings,
              fixture.keys.actions.keys.first == registration, fixture.keys.actions.count == 1,
              fixture.headphones.writes.withLock({ $0.isEmpty }) else { throw CheckFailed.language }
        print("PASS live language selection, persistence, menu titles and shortcut feedback")
        clickSetting(85, 301)
        try await settle()
        guard session.selection == .tool(.keepAwake) else { throw CheckFailed.navigation }
        clickSetting(686, 200)
        try await settle()
        guard let awake = root.tools.keepAwake, !awake.isEngaged, fixture.keys.actions.count == 2
        else { throw CheckFailed.toggle }
        try await check(settings, name: "awake-settings", top: settingsTop)
        try await choose(1, count: AwakeDuration.allCases.count, y: 261) { awake.defaultDuration == .thirty }
        clickSetting(686, 312)
        try await settle()
        guard awake.startOnLaunch, !awake.isEngaged else { throw CheckFailed.toggle }
        try await check(settings, name: "awake-launch", top: settingsTop)
        clickSetting(85, 187)
        try await settle()
        guard session.selection == .shortcuts else { throw CheckFailed.navigation }
        try await check(settings, name: "both-shortcuts", top: settingsTop)
        clickSetting(85, 301)
        try await settle()
        fixture.keys.press(.defaultKeepAwake)
        guard awake.session?.duration == .thirty else { throw CheckFailed.toggle }
        clickSetting(686, 200)
        try await settle()
        guard root.tools.keepAwake == nil, !awake.isEngaged, fixture.keys.actions.count == 1
        else { throw CheckFailed.toggle }
        clickSetting(85, 264)
        try await settle()
        guard session.selection == .tool(.listeningModes) else { throw CheckFailed.navigation }
        try command("m", key: kVK_ANSI_M, in: settings)
        try await waitUntil { settings.isMiniaturized }
        try await settle()
        guard NSApp.activationPolicy() == .regular else { throw CheckFailed.activation }
        _ = appDelegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
        try await waitUntil { !settings.isMiniaturized && settings.isKeyWindow }
        try await checkMenuOwnership(true)
        guard !controller.isVisible, session.selection == .tool(.listeningModes) else { throw CheckFailed.navigation }
        print("PASS Command-M and Dock reopen preserve the active settings page")
        try await settle()
        try await check(settings, name: "settings", top: settingsTop)
        clickSetting(686, 252)
        try await settle()
        guard !root.tools.isEnabled(.listeningModes), fixture.keys.actions.isEmpty else { throw CheckFailed.toggle }
        try await check(settings, name: "disabled", top: settingsTop)
        settings.performClose(nil)
        try await settle()
        try await checkMenuOwnership(false)
        clickMenuBar()
        try await settle()
        guard controller.isVisible, !settings.isVisible else { throw CheckFailed.navigation }
        try await check(panel, name: "disabled-home", top: top)
        clickSettings()
        try await settle()
        guard settings.isVisible, root.settingsController?.window === settings,
              !controller.isVisible, root.tools.isEmpty, session.selection == .general else { throw CheckFailed.navigation }
        clickSetting(85, 149)
        try await settle()
        guard session.selection == .catalog else { throw CheckFailed.navigation }
        try await check(settings, name: "catalog", top: settingsTop)
        clickSetting(654, 160)
        try await settle()
        guard root.tools.isEnabled(.listeningModes), fixture.keys.actions.count == 1 else { throw CheckFailed.toggle }
        settings.performClose(nil)
        try await settle()
        clickMenuBar()
        try await settle()
        guard let tool = root.tools.listeningModes, tool.status.issue == .selectHeadphones else {
            print("Panel visible", controller.isVisible, "application active", NSApp.isActive,
                  "output", String(describing: root.tools.listeningModes?.status.issue))
            throw CheckFailed.state
        }
        try await check(panel, name: "back", top: top)

        click(panel, x: 309, fromTop: 34)
        try await settle()
        guard settings.isVisible, !controller.isVisible else { throw CheckFailed.navigation }
        guard root.settingsController?.session.selection == .shortcuts else { throw CheckFailed.navigation }
        try await check(settings, name: "shortcuts", top: settingsTop)
        clickSetting(698, 158)
        try await settle()
        guard tool.shortcuts.saved == nil, fixture.keys.actions.isEmpty else { throw CheckFailed.recording }
        try await check(settings, name: "cleared", top: settingsTop)
        clickSetting(263, 203)
        try await settle()
        guard tool.shortcuts.saved == .defaultToggle, fixture.keys.actions.count == 1 else { throw CheckFailed.recording }
        clickSetting(698, 158)
        try await settle()
        guard tool.shortcuts.saved == nil, fixture.keys.actions.isEmpty else { throw CheckFailed.recording }
        clickSetting(679, 158)
        try await settle()
        try await check(settings, name: "recording", top: settingsTop)
        guard tool.shortcuts.recording, let key = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.control, .shift],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: settings.windowNumber, context: nil,
            characters: "N", charactersIgnoringModifiers: "n", isARepeat: false, keyCode: UInt16(kVK_ANSI_N)
        ) else { throw CheckFailed.recording }
        NSApp.postEvent(key, atStart: false)
        try await settle()
        guard tool.shortcuts.saved == .defaultToggle, fixture.keys.actions.count == 1 else { throw CheckFailed.recording }
        try await check(settings, name: "bound-offline", top: settingsTop)
        clickSetting(638, 158)
        try await settle()
        guard tool.shortcuts.recording, fixture.keys.actions.isEmpty else { throw CheckFailed.recording }
        clickMenuBar()
        try await settle()
        guard controller.isVisible, settings.isVisible, !tool.shortcuts.recording,
              fixture.keys.actions.count == 1 else { throw CheckFailed.focus }
        try command(",", key: kVK_ANSI_Comma, in: panel)
        try await settle()
        guard !controller.isVisible, settings.isVisible, settings.isKeyWindow,
              root.settingsController?.window === settings, session.selection == .shortcuts else { throw CheckFailed.settingsKey }
        clickSetting(638, 158)
        try await settle()
        guard tool.shortcuts.recording else { throw CheckFailed.recording }
        try command("w", key: kVK_ANSI_W, in: settings)
        try await settle()
        guard !tool.shortcuts.recording, fixture.keys.actions.count == 1, !settings.isVisible,
              tool.shortcuts.saved == .defaultToggle else { throw CheckFailed.closeKey }
        print("PASS focus, Command-comma and Command-W")
        try await checkMenuOwnership(false)
        clickMenuBar()
        try await settle()
        guard controller.isVisible, !settings.isVisible else { throw CheckFailed.navigation }
        try command(",", key: kVK_ANSI_Comma, in: panel)
        try await settle()
        guard !controller.isVisible, settings.isVisible, session.selection == .general,
              root.settingsController?.window === settings else { throw CheckFailed.settingsKey }
        clickMenuBar()
        try await settle()
        click(panel, x: 309, fromTop: 34)
        try await settle()
        guard !controller.isVisible, settings.isVisible, session.selection == .shortcuts,
              root.settingsController?.window === settings else { throw CheckFailed.navigation }
        print("PASS Command-comma reopens General and the keycap targets Shortcuts in the open window")
        try await checkMenuOwnership(true)
        guard let menu = NSApp.mainMenu?.items.first?.submenu,
              let item = menu.item(withTitle: preferences.language("About Noon")) else { throw CheckFailed.navigation }
        menu.performActionForItem(at: menu.index(of: item))
        try await settle()
        guard let about = NSApp.keyWindow, about !== settings else { throw CheckFailed.about }
        settings.performClose(nil)
        try await settle()
        try await checkMenuOwnership(true)
        try command("w", key: kVK_ANSI_W, in: about)
        try await settle()
        guard !about.isVisible else { throw CheckFailed.about }
        try await checkMenuOwnership(false)
        print("PASS closing the last standalone window returns Noon to the status bar")

        let context = root.statusItemController.makeMenu()
        guard let entry = context.item(withTitle: preferences.language("Settings") + "…") else {
            throw CheckFailed.settingsKey
        }
        context.performActionForItem(at: context.index(of: entry))
        try await settle()
        try await checkMenuOwnership(true)
        guard settings.isKeyWindow, session.selection == .general else { throw CheckFailed.settingsKey }
        settings.performClose(nil)
        try await settle()
        try await checkMenuOwnership(false)
        print("PASS status context menu opens Settings directly")
        clickMenuBar()
        try await settle()
        guard controller.isVisible, !settings.isVisible else { throw CheckFailed.navigation }

        fixture.headphones.issue.withLock { $0 = .selectOutput }
        tool.refresh()
        try await settle()
        guard tool.status.issue == .selectOutput else { throw CheckFailed.state }
        try await check(panel, name: "choose-output", top: top)
        fixture.headphones.mode.withLock { $0 = .noiseCancellation }
        fixture.headphones.issue.withLock { $0 = nil }
        tool.refresh()
        try await settle()
        guard tool.status.allows(.toggle) else { throw CheckFailed.state }
        try await check(panel, name: "ready", top: top)
        let readyFrame = panel.frame
        click(panel, x: 262, fromTop: 87)
        try await Task.sleep(for: .milliseconds(160))
        guard tool.pending == .transparency, tool.device?.mode == .noiseCancellation,
              panel.frame == readyFrame else { throw CheckFailed.state }
        try await check(panel, name: "switching", top: top)
        try await waitForConfirmation(tool)
        guard tool.device?.mode == .transparency else { throw CheckFailed.navigation }
        try await check(panel, name: "transparency", top: top)
        fixture.keys.press(.defaultToggle)
        try await waitForConfirmation(tool)
        guard controller.isVisible else { throw CheckFailed.lostFocus }
        guard tool.device?.mode == .noiseCancellation else { throw CheckFailed.toggle }
        try await checkFeedback(root.preferences.language(ListeningMode.noiseCancellation.titleKey), name: "noise-hud", avoiding: panel.frame)

        try keyDown("\u{1b}", key: kVK_Escape, modifiers: [], in: panel)
        try await settle()
        guard !controller.isVisible else { throw CheckFailed.navigation }
        fixture.keys.press(.defaultToggle)
        try await waitForConfirmation(tool)
        try await checkFeedback(root.preferences.language(ListeningMode.transparency.titleKey), name: "transparency-hud")
        clickMenuBar()
        try await settle()
        guard tool.device?.mode == .transparency else { throw CheckFailed.state }
        panel.appearance = NSAppearance(named: .aqua)
        try await settle()
        try await check(panel, name: "ready-light", top: top)
        fixture.headphones.name.withLock { $0 = "Studio Headphones — a very long device name — Find My" }
        tool.shortcuts.bind(KeyChord(keyCode: UInt32(kVK_Space), modifiers: KeyChord.modifierMask))
        tool.refresh()
        try await settle()
        guard panel.frame == readyFrame else { throw CheckFailed.state }
        try await check(panel, name: "long-shortcut", top: top)
        settings.appearance = NSAppearance(named: .aqua)
        click(panel, x: 309, fromTop: 34)
        try await settle()
        guard settings.isVisible, !controller.isVisible else { throw CheckFailed.navigation }
        try await check(settings, name: "long-recorded", top: settingsTop)
        tool.shortcuts.bind(.defaultToggle)
        root.openSettings(.tool(.listeningModes))
        try await settle()
        try await check(settings, name: "settings-light", top: settingsTop)
        settings.performClose(nil)
        try await settle()
        fixture.headphones.mode.withLock { $0 = nil }
        clickMenuBar()
        try await settle()
        guard controller.isVisible, !tool.status.allows(.toggle) else { throw CheckFailed.state }
        try await check(panel, name: "disconnected-light", top: top)
        clickSettings()
        try await waitUntil { settings.isVisible && !controller.isVisible && session.selection == .general }
        try await settle()
        settings.performClose(nil)
        try await waitUntil { !settings.isVisible && NSApp.activationPolicy() == .accessory }
        try await settle()
        clickMenuBar()
        try await waitUntil { controller.isVisible && !settings.isVisible }
        try await settle()
        try await check(panel, name: "reopened", top: top)

        clickMenuBar()
        try await settle()
        guard !controller.isVisible else { throw CheckFailed.navigation }
        fixture.keys.press(.defaultToggle)
        try await settle()
        try await checkFeedback(root.preferences.language(ListeningError.selectHeadphones.messageKey), name: "offline-hud")
        guard fixture.headphones.writes.withLock({ $0 }) == [.transparency, .noiseCancellation, .transparency]
        else { throw CheckFailed.shortcutFeedback }

        clickMenuBar()
        try await settle()
        guard controller.isVisible, fixture.keys.actions.count == 1 else { throw CheckFailed.reopen }
        verifyQuit = {
            fixture.cleanup()
            return fixture.keys.actions.isEmpty && root.tools.isEmpty && !controller.isVisible
        }
        click(panel, x: 312, fromTop: panel.frame.height - 21)
        try await Task.sleep(for: .seconds(1))
        throw CheckFailed.quit
    }

    private func checkFeedback(_ label: String, name: String, avoiding panel: NSRect? = nil) async throws {
        guard let hud = NSApp.windows.first(where: {
            $0.isVisible && $0.level == .statusBar && $0.styleMask.contains(.nonactivatingPanel)
        }), let screen = hud.screen, !hud.isKeyWindow, hud.accessibilityLabel() == label,
            panel?.intersects(hud.frame) != true else { throw CheckFailed.shortcutFeedback }
        guard hud.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) ==
            NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) else { throw CheckFailed.appearance }
        let top = screen.visibleFrame.maxY - 28
        let target = panel.map { abs(hud.frame.maxY - top) < 1 ? top : $0.minY - 10 } ?? top
        try await check(hud, name: name, top: target)
    }

    private func checkMonitor(_ root: CompositionRoot, panel: NSWindow,
                              top: CGFloat, reopen: () -> Void) async throws {
        guard let monitor = root.tools.systemMonitor, !monitor.isSampling else { throw CheckFailed.state }
        click(panel, x: 216, fromTop: 26)
        try await waitUntil { monitor.history.entries.count >= 2 }
        guard monitor.isSampling, root.tools.current?.id == .systemMonitor,
              let sample = monitor.history.latest, sample.cpu != nil, sample.memory != nil, sample.uptime > 0
        else { throw CheckFailed.state }
        let height = panel.frame.height
        try await check(panel, name: "monitor", top: top)
        root.preferences.theme = .light
        try await settle()
        try await check(panel, name: "monitor-light", top: top)
        root.preferences.theme = .dark
        try command("k", key: kVK_ANSI_K, in: panel)
        try await waitUntil { !monitor.isSampling && root.panelController.session.directory != nil }
        try await settle()
        try await check(panel, name: "monitor-all", top: top)
        try keyDown("\u{1b}", key: kVK_Escape, modifiers: [], in: panel)
        try await waitUntil { monitor.isSampling && !monitor.waitingForSample }
        try await settle()
        guard panel.frame.height == height else { throw CheckFailed.state }
        reopen()
        try await waitUntil { !panel.isVisible && !monitor.isSampling }
        try await settle()
        reopen()
        try await waitUntil { panel.isVisible && monitor.isSampling }
        try await settle()
        click(panel, x: 54, fromTop: 26)
        try await waitUntil { root.tools.current?.id == .listeningModes && !monitor.isSampling }
        root.tools.setEnabled(false, for: .systemMonitor)
        try await settle()
        guard monitor.history.entries.isEmpty else { throw CheckFailed.state }
        print("PASS System Monitor readings, appearance, directory, dismissal, reopening, switching and disabling")
    }

    private func checkKeepAwake(_ root: CompositionRoot, fixture: ToolFixture, panel: NSWindow,
                                top: CGFloat, reopen: () -> Void) async throws {
        guard let awake = root.tools.keepAwake, awake.shortcuts.saved == .defaultKeepAwake,
              fixture.keys.actions.count == 2, !awake.isEngaged else { throw CheckFailed.recording }
        func tap(_ x: CGFloat, _ y: CGFloat) async throws {
            guard panel.isVisible else { throw CheckFailed.missingPanel }
            click(panel, x: x, fromTop: y)
            try await settle()
        }
        func verifySelection(_ id: ToolID) async throws {
            do {
                try await waitUntil {
                    panel.isVisible && root.tools.current?.id == id && awake.panelVisible == (id == .keepAwake)
                }
            } catch {
                print("Tool selection expected", id.rawValue, "actual", root.tools.current?.id.rawValue ?? "none",
                      "visible", panel.isVisible, "key", panel.isKeyWindow, "active", NSApp.isActive)
                throw error
            }
        }
        try await check(panel, name: "both", top: top)
        try await tap(236, 26)
        try await verifySelection(.keepAwake)
        try await check(panel, name: "awake", top: top)
        try await tap(319, 80)
        guard awake.session?.duration == .hour else { throw CheckFailed.toggle }
        try await tap(136, 127)
        guard let timed = awake.session, timed.duration == .thirty else { throw CheckFailed.toggle }
        try await tap(325, panel.frame.height - 68)
        guard awake.keepDisplayOn, awake.session == timed else { throw CheckFailed.toggle }
        try await Task.sleep(for: .seconds(1))
        try await check(panel, name: "awake-timer", top: top)
        try await tap(88, 28)
        try await verifySelection(.listeningModes)
        guard awake.session == timed else { throw CheckFailed.state }
        try await check(panel, name: "awake-background", top: top)
        try command("k", key: kVK_ANSI_K, in: panel)
        try await waitUntil { root.panelController.session.directory != nil && panel.firstResponder is NSTextView }
        try await settle()
        guard panel.isKeyWindow, awake.session == timed else { throw CheckFailed.focus }
        try await check(panel, name: "directory", top: top)
        try keyDown("k", key: kVK_ANSI_K, modifiers: [], in: panel)
        try await settle()
        guard root.panelController.session.directory?.query == "k" else { throw CheckFailed.focus }
        try keyDown("\u{1b}", key: kVK_Escape, modifiers: [], in: panel)
        try await settle()
        guard root.panelController.session.directory?.query == "" else { throw CheckFailed.navigation }
        try keyDown("\u{1b}", key: kVK_Escape, modifiers: [], in: panel)
        try await settle()
        guard panel.isVisible, root.panelController.session.directory == nil else { throw CheckFailed.navigation }
        reopen()
        try await settle()
        guard !panel.isVisible, awake.session == timed else { throw CheckFailed.navigation }
        fixture.keys.press(.defaultKeepAwake)
        try await settle()
        guard !awake.isEngaged else { throw CheckFailed.toggle }
        try await checkFeedback(root.preferences.language("Keep Awake is off"), name: "awake-hud")
        reopen()
        try await settle()
        try await tap(230, 28)
        try await verifySelection(.keepAwake)
        try await tap(220, 164)
        guard awake.session?.duration == .indefinite else { throw CheckFailed.toggle }
        try await check(panel, name: "awake-indefinite", top: top)
        try await tap(220, 164)
        guard !awake.isEngaged else { throw CheckFailed.toggle }
        root.preferences.theme = .light
        try await tap(300, 164)
        try await check(panel, name: "awake-until", top: top)
        try await tap(317, 205)
        guard awake.session?.end != nil, awake.session?.duration == nil else { throw CheckFailed.toggle }
        try await check(panel, name: "awake-light", top: top)
        let menu = root.statusItemController.makeMenu()
        guard let stop = menu.item(withTitle: root.preferences.language("Stop Keeping Awake"))
        else { throw CheckFailed.navigation }
        menu.performActionForItem(at: menu.index(of: stop))
        guard !awake.isEngaged else { throw CheckFailed.toggle }
        root.tools.setEnabled(false, for: .listeningModes)
        awake.shortcuts.bind(KeyChord(keyCode: UInt32(kVK_Space), modifiers: KeyChord.modifierMask))
        try await settle()
        try await check(panel, name: "awake-solo", top: top)
        guard root.tools.current?.id == .keepAwake, fixture.keys.actions.count == 1 else { throw CheckFailed.toggle }
        awake.shortcuts.bind(.defaultKeepAwake)
        root.tools.setEnabled(true, for: .listeningModes)
        root.preferences.theme = .dark
        root.tools.setEnabled(false, for: .keepAwake)
        try await settle()
        guard root.tools.current?.id == .listeningModes else { throw CheckFailed.navigation }
        print("PASS tool switching, awake duration, display, hidden shortcut, custom time and context menu")
    }

    private enum CheckFailed: Error {
        case activation, about, appearance, statusItemToggle
        case language, login, missingStatusItem, missingPanel, navigation, capture, state, toggle, recording, reopen
        case shortcutFeedback, lostFocus, timedOut, quit, focus, settingsKey, closeKey
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(3)
        while !condition() {
            guard ContinuousClock.now < deadline else { throw CheckFailed.timedOut }
            try await Task.sleep(for: .milliseconds(40))
        }
    }

    private func checkMenuOwnership(_ expected: Bool) async throws {
        let policy: NSApplication.ActivationPolicy = expected ? .regular : .accessory
        guard NSApp.activationPolicy() == policy else { throw CheckFailed.activation }
        do {
            try await waitUntil {
                let owner = NSWorkspace.shared.menuBarOwningApplication?.processIdentifier
                return owner != nil && (owner == ProcessInfo.processInfo.processIdentifier) == expected
            }
        } catch {
            print("Menu bar owner expected", expected,
                  "AppKit active", NSApp.isActive, "running active", NSRunningApplication.current.isActive,
                  "keyWindow", NSApp.keyWindow?.title ?? "-",
                  "menu owner", NSWorkspace.shared.menuBarOwningApplication?.processIdentifier ?? -1,
                  "frontmost", NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1,
                  "test app", ProcessInfo.processInfo.processIdentifier)
            throw error
        }
        print("PASS menu bar ownership", expected)
    }

    private func waitForConfirmation(_ tool: ListeningModesTool) async throws {
        for _ in 0..<120 {
            if tool.pending == nil { return try await settle() }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw CheckFailed.timedOut
    }

    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(240))
    }

    private func command(_ text: String, key: Int, in window: NSWindow) throws {
        try keyDown(text, key: key, modifiers: .command, in: window)
    }

    private func keyDown(_ text: String, key: Int, modifiers: NSEvent.ModifierFlags, in window: NSWindow) throws {
        guard let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: UInt16(key)
        ) else { throw CheckFailed.navigation }
        NSApp.postEvent(event, atStart: false)
    }

    private func click(_ panel: NSWindow, x: CGFloat, fromTop: CGFloat) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(
                with: type, location: CGPoint(x: x, y: panel.frame.height - fromTop), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1
            ) else { continue }
            NSApp.postEvent(event, atStart: false)
        }
    }

    private func check(_ panel: NSWindow, name: String, top: CGFloat) async throws {
        let available = try await SCShareableContent.currentProcess
        guard let window = available.windows.first(where: { $0.windowID == CGWindowID(panel.windowNumber) })
        else { throw CheckFailed.missingPanel }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let config = SCStreamConfiguration()
        config.ignoreShadowsSingleWindow = true
        config.showsCursor = false
        config.backgroundColor = .clear
        config.width = Int(panel.frame.width * panel.backingScaleFactor)
        config.height = Int(panel.frame.height * panel.backingScaleFactor)
        let capture = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        let bitmap = NSBitmapImageRep(cgImage: capture)
        if let path = ProcessInfo.processInfo.environment["NOON_PREVIEW_DIR"] {
            let folder = URL(fileURLWithPath: path, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard let data = bitmap.representation(using: .png, properties: [:]) else { throw CheckFailed.capture }
            try data.write(to: folder.appendingPathComponent("panel-\(name).png"))
        }
        let width = bitmap.pixelsWide
        let height = bitmap.pixelsHigh
        func opaque(_ x: Int, _ y: Int) -> Bool {
            (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5
        }
        let topGap = (0..<height).first { opaque(width / 2, $0) } ?? height
        let bottomGap = (0..<height).first { opaque(width / 2, height - 1 - $0) } ?? height
        let cornersClear = [1, width - 2].allSatisfy { x in !opaque(x, 1) && !opaque(x, height - 2) }
        let contentHeight = panel.contentView?.bounds.height ?? 0
        let expectedHeight = panel.contentRect(forFrameRect: panel.frame).height
        let fits = contentHeight == expectedHeight && abs(panel.frame.maxY - top) < 1
        let passed = fits && topGap <= 1 && bottomGap <= 1 && cornersClear
        print(passed ? "PASS" : "FAIL", name, "window", panel.frame.height, "content", contentHeight,
              "blank pixels", topGap, bottomGap, "rounded corners", cornersClear)
        if !passed { failures += 1 }
    }
}
