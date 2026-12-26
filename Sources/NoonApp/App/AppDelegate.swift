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
        installMainMenu()

        if ProcessInfo.processInfo.arguments.contains("--open-settings") {
            root.openSettings()
        } else if ProcessInfo.processInfo.arguments.contains("--open-panel") {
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

    func applicationWillTerminate(_ notification: Notification) {
        compositionRoot?.shutdown()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        compositionRoot?.openPanel()
        return false
    }

    private func installMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "Noon")
        let settings = NSMenuItem(
            title: localized("Settings") + "…", action: #selector(openSettingsAction(_:)), keyEquivalent: ","
        )
        settings.target = self
        appMenu.addItem(settings)
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: localized("Hide Noon"),
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        appMenu.addItem(.separator())
        let close = NSMenuItem(title: localized("Close"), action: #selector(closeWindowAction(_:)), keyEquivalent: "w")
        close.target = self
        appMenu.addItem(close)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: localized("Quit Noon"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)
        NSApp.mainMenu = mainMenu
    }

    @objc private func openSettingsAction(_ sender: Any?) {
        compositionRoot?.openSettings()
    }

    @objc private func closeWindowAction(_ sender: Any?) {
        compositionRoot?.closeFrontWindow()
    }
}
