// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var compositionRoot: CompositionRoot?

    func applicationWillFinishLaunching(_ notification: Notification) {
        if NSApp.activationPolicy() != .accessory { NSApp.setActivationPolicy(.accessory) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        start(with: CompositionRoot())
    }

    func start(with root: CompositionRoot) {
        compositionRoot = root
        NSApp.appearance = root.preferences.theme.appearance
        root.preferences.onThemeChange = { NSApp.appearance = $0.appearance }
        installMainMenu(in: root.preferences.language)
        root.onLanguageChange = { [weak self] in self?.installMainMenu(in: $0) }
        NotificationCenter.default.addObserver(
            self, selector: #selector(systemLocaleChanged(_:)),
            name: NSLocale.currentLocaleDidChangeNotification, object: nil
        )

        root.tools.applicationDidLaunch()
        let arguments = ProcessInfo.processInfo.arguments
        let openMonitor = arguments.contains("--open-monitor")
        if arguments.contains("--open-settings") {
            root.openSettings()
        } else if arguments.contains("--open-panel") || openMonitor {
            if openMonitor { root.tools.select(.systemMonitor) }
            Task { @MainActor in
                for _ in 0..<12 {
                    if let anchor = root.statusItemController.button?.window, anchor.isVisible, !anchor.frame.isEmpty {
                        break
                    }
                    try? await Task.sleep(for: .milliseconds(40))
                }
                if !root.panelController.isVisible { root.openPanel() }
            }
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        compositionRoot?.preferences.refreshSystemLanguage()
    }

    @objc private nonisolated func systemLocaleChanged(_ notification: Notification) {
        Task { @MainActor [weak self] in self?.compositionRoot?.preferences.refreshSystemLanguage() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        NotificationCenter.default.removeObserver(self, name: NSLocale.currentLocaleDidChangeNotification, object: nil)
        compositionRoot?.shutdown()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if sender.activationPolicy() == .regular {
            compositionRoot?.openSettings()
        } else {
            compositionRoot?.openPanel()
        }
        return false
    }

    private func installMainMenu(in localized: AppLanguage) {
        let mainMenu = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let menu = NSMenu(title: title)
            mainMenu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = menu
            return menu
        }

        let app = submenu("Noon")
        app.addItem(withTitle: localized("About Noon"), action: #selector(openAboutAction), keyEquivalent: "").target = self
        app.addItem(.separator())
        app.addItem(withTitle: localized("Settings") + "…", action: #selector(openSettingsAction), keyEquivalent: ",").target = self
        app.addItem(.separator())
        app.addItem(withTitle: localized("Hide Noon"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(
            withTitle: localized("Hide Others"), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h"
        ).keyEquivalentModifierMask = [.command, .option]
        app.addItem(withTitle: localized("Show All"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: localized("Quit Noon"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        // Leave editing actions untargeted so AppKit validates them against the current first responder.
        let edit = submenu(localized("Edit"))
        edit.addItem(withTitle: localized("Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: localized("Redo"), action: Selector(("redo:")), keyEquivalent: "z")
            .keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: localized("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: localized("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: localized("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: localized("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let window = submenu(localized("Window"))
        window.addItem(withTitle: localized("Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: localized("Zoom"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.addItem(.separator())
        window.addItem(withTitle: localized("Close"), action: #selector(closeWindowAction), keyEquivalent: "w").target = self

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = window
    }

    @objc private func openAboutAction(_ sender: Any?) {
        compositionRoot?.openAbout()
    }

    @objc private func openSettingsAction(_ sender: Any?) {
        compositionRoot?.openSettings()
    }

    @objc private func closeWindowAction(_ sender: Any?) {
        compositionRoot?.closeFrontWindow()
    }
}
