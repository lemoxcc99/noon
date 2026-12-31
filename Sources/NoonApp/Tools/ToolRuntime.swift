// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Observation
import SwiftUI

struct ToolID: RawRepresentable, Hashable, Sendable {
    let rawValue: String

    // Preserve existing enabled, customised and intentionally cleared preferences on upgrade.
    var preferencePrefix: String { self == .listeningModes ? "tools.airpods" : "tools.\(rawValue)" }
    var preference: String { preferencePrefix + ".enabled" }
}

@MainActor
struct ToolRegistration: Identifiable {
    let id: ToolID
    let titleKey: String
    let symbol: String
    let summaryKey: String
    var artwork: ToolArtwork = .symbol
    var shortcutTitleKey: String?
    let make: @MainActor () -> any NoonTool
}

@MainActor
protocol NoonTool: AnyObject {
    var isEngaged: Bool { get }
    var shortcutBindings: ShortcutBindings? { get }
    var settingsContent: AnyView? { get }
    func contextMenuItems(in language: AppLanguage) -> [NSMenuItem]
    func quickActions(openSettings: @escaping () -> Void) -> AnyView
    func start()
    func applicationDidLaunch()
    func setPanelVisible(_ visible: Bool)
    func stop()
}

extension NoonTool {
    func applicationDidLaunch() {}
    var isEngaged: Bool { false }
    var shortcutBindings: ShortcutBindings? { nil }
    var settingsContent: AnyView? { nil }
    func contextMenuItems(in language: AppLanguage) -> [NSMenuItem] { [] }
}

@MainActor
@Observable
final class ToolRuntime {
    let catalog: [ToolRegistration]
    private let defaults: UserDefaults
    private var active: [ToolID: any NoonTool] = [:]
    private(set) var panelVisible = false
    private var selectedID: ToolID?

    var isEmpty: Bool { active.isEmpty }
    var enabled: [ToolRegistration] { catalog.filter { isEnabled($0.id) } }
    var current: ToolRegistration? { catalog.first { $0.id == selectedID } }
    var bindings: [ShortcutBindings] { active.values.compactMap(\.shortcutBindings) }

    init(defaults: UserDefaults, catalog: [ToolRegistration]) {
        precondition(Set(catalog.map(\.id)).count == catalog.count, "Each tool needs a unique ID")
        self.defaults = defaults
        self.catalog = catalog
        for entry in catalog where defaults.object(forKey: entry.id.preference) as? Bool ?? true {
            activate(entry)
        }
    }

    func applicationDidLaunch() {
        // Activating tools later in Settings must not retrigger launch-only actions.
        for tool in active.values { tool.applicationDidLaunch() }
    }

    func tool(_ id: ToolID) -> (any NoonTool)? { active[id] }
    func isEnabled(_ id: ToolID) -> Bool { active[id] != nil }

    func setEnabled(_ enabled: Bool, for id: ToolID) {
        guard enabled != isEnabled(id), let entry = catalog.first(where: { $0.id == id }) else { return }
        if enabled {
            activate(entry)
        } else {
            active.removeValue(forKey: id)?.stop()
            if selectedID == id {
                selectedID = nil
                if let next = self.enabled.first { select(next.id) }
            }
        }
        defaults.set(enabled, forKey: id.preference)
    }

    func select(_ id: ToolID) {
        guard selectedID != id, let next = active[id] else { return }
        if panelVisible, let selectedID { active[selectedID]?.setPanelVisible(false) }
        selectedID = id
        if panelVisible { next.setPanelVisible(true) }
    }

    func setPanelVisible(_ visible: Bool) {
        guard visible != panelVisible else { return }
        panelVisible = visible
        if let selectedID { active[selectedID]?.setPanelVisible(visible) }
    }

    func shutdown() {
        for tool in active.values { tool.stop() }
        active.removeAll()
        selectedID = nil
        panelVisible = false
    }

    private func activate(_ entry: ToolRegistration) {
        guard active[entry.id] == nil else { return }
        let tool = entry.make()
        active[entry.id] = tool
        tool.start()
        if selectedID == nil { select(entry.id) }
    }
}
