// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import NoonCore

@MainActor
final class CompositionRoot {
    private let defaults: UserDefaults
    private let listeningModesFactory: @MainActor () -> ListeningModesTool
    private let hud = ListeningHUD()

    private(set) lazy var tools = ToolRuntime(defaults: defaults, catalog: [
        .listeningModes { [unowned self] in self.makeListeningModesTool() }
    ])
    private(set) lazy var panelController = WorkbenchPanelController(
        tools: tools, activationHandoff: ActivationHandoff()
    )
    let statusItemController = StatusItemController()
    private(set) var settingsController: SettingsWindowController?

    init(defaults: UserDefaults = .standard, listeningModesFactory: (@MainActor () -> ListeningModesTool)? = nil) {
        self.defaults = defaults
        self.listeningModesFactory = listeningModesFactory ?? {
            ListeningModesTool(shortcuts: ShortcutBindings(defaults: defaults, registry: GlobalHotKeys.shared))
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
        panelController.dismiss(restorePreviousApp: false)
        hud.hide()
        if settingsController == nil {
            settingsController = SettingsWindowController(tools: tools)
        }
        settingsController?.show(destination)
    }

    func closeFrontWindow() {
        if panelController.isVisible {
            panelController.dismiss(restorePreviousApp: true)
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

    private func makeListeningModesTool() -> ListeningModesTool {
        let tool = listeningModesFactory()
        tool.onResult = { [weak self] command, result in
            guard let self else { return }
            if command == .toggle || !self.panelController.isVisible || self.tools.current?.id != .listeningModes {
                self.hud.show(result, avoiding: self.panelController.visibleFrame)
            }
        }
        return tool
    }
}
