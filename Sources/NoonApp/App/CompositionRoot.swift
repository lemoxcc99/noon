// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import NoonCore

@MainActor
final class CompositionRoot {
    let preferences: AppPreferences
    var onLanguageChange: ((AppLanguage) -> Void)?
    private let defaults: UserDefaults
    private let listeningModesFactory: @MainActor () -> ListeningModesTool
    private let hotKeys: any HotKeyRegistering
    private let hud = ToolHUD()
    private let activation = WindowActivationPolicy()

    private(set) lazy var tools = ToolRuntime(defaults: defaults, catalog: [
        .listeningModes { [unowned self] in self.makeListeningModesTool() },
        .keepAwake { [unowned self] in self.makeKeepAwakeTool() },
        .systemMonitor { SystemMonitorTool() }
    ])
    private(set) lazy var panelController = WorkbenchPanelController(
        tools: tools, preferences: preferences, activationHandoff: ActivationHandoff()
    )
    let statusItemController: StatusItemController
    private(set) var settingsController: SettingsWindowController?

    init(
        defaults: UserDefaults = .standard,
        loginItem: any LoginItemService = SystemLoginItem(),
        hotKeys: any HotKeyRegistering = GlobalHotKeys.shared,
        listeningModesFactory: (@MainActor () -> ListeningModesTool)? = nil
    ) {
        self.defaults = defaults
        self.hotKeys = hotKeys
        preferences = AppPreferences(defaults: defaults, loginItem: loginItem)
        statusItemController = StatusItemController(preferences: preferences)
        self.listeningModesFactory = listeningModesFactory ?? {
            ListeningModesTool(shortcuts: ShortcutBindings(defaults: defaults, registry: hotKeys))
        }
        preferences.onLanguageChange = { [weak self] language in
            self?.settingsController?.window?.title = language("Noon Settings")
            self?.hud.hide()
            self?.onLanguageChange?(language)
        }
        statusItemController.tools = tools
        statusItemController.onTogglePanel = { [weak self] button in
            self?.panelController.toggle(anchoredTo: button)
        }
        statusItemController.onSettings = { [weak self] in self?.openSettings() }
        statusItemController.onQuit = { NSApp.terminate(nil) }
        panelController.session.onSettings = { [weak self] destination in
            self?.openSettings(destination)
        }
        panelController.session.onQuit = statusItemController.onQuit
        panelController.onVisibilityChanged = { [weak self] visible in
            self?.statusItemController.isPanelVisible = visible
            if visible { self?.hud.hide() }
        }
    }

    func openPanel() {
        panelController.show(anchoredTo: statusItemController.button)
    }

    func openSettings(_ destination: SettingsDestination? = nil) {
        let overFullScreen = panelController.isVisible ? panelController.openedOverFullScreen
            : FullScreenSpace.isActive(on: NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)
        panelController.dismiss(restorePreviousApp: false)
        hud.hide()
        if settingsController == nil {
            settingsController = SettingsWindowController(tools: tools, preferences: preferences, activation: activation)
        }
        settingsController?.show(destination, overFullScreen: overFullScreen)
    }

    func openAbout() {
        panelController.dismiss(restorePreviousApp: false)
        NSApp.orderFrontStandardAboutPanel(nil)
        if let about = NSApp.keyWindow, about !== settingsController?.window {
            activation.include(about)
        }
    }

    func closeFrontWindow() {
        if panelController.isVisible {
            panelController.dismiss(restorePreviousApp: true)
        } else if let key = NSApp.keyWindow, key !== settingsController?.window {
            key.performClose(nil)
        } else {
            settingsController?.close()
        }
    }

    func shutdown() {
        panelController.dismiss(restorePreviousApp: false)
        settingsController?.close()
        tools.shutdown()
        hud.hide()
    }

    private func makeKeepAwakeTool() -> KeepAwakeTool {
        let tool = KeepAwakeTool(defaults: defaults, registry: hotKeys)
        tool.onFeedback = { [weak self] feedback in
            guard let self else { return }
            let message = feedback.message(in: self.preferences.language)
            self.hud.show(label: message.label, symbol: message.symbol, avoiding: self.panelController.visibleFrame)
        }
        return tool
    }

    private func makeListeningModesTool() -> ListeningModesTool {
        let tool = listeningModesFactory()
        tool.onResult = { [weak self] command, result in
            guard let self else { return }
            if command == .toggle || !self.panelController.isVisible || self.tools.current?.id != .listeningModes {
                self.hud.show(result, language: self.preferences.language, avoiding: self.panelController.visibleFrame)
            }
        }
        return tool
    }
}
