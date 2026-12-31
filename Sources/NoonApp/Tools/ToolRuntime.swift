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
    var activityEnd: Date? { get }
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
    var activityEnd: Date? { nil }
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
    private static let favoritesKey = "panel.favoriteTools"
    static let favoriteLimit = 5
    private var favoriteIDs: [ToolID]?

    var isEmpty: Bool { active.isEmpty }
    var enabled: [ToolRegistration] { catalog.filter { isEnabled($0.id) } }
    var current: ToolRegistration? { catalog.first { $0.id == selectedID } }
    var bindings: [ShortcutBindings] { active.values.compactMap(\.shortcutBindings) }

    init(defaults: UserDefaults, catalog: [ToolRegistration]) {
        precondition(Set(catalog.map(\.id)).count == catalog.count, "Each tool needs a unique ID")
        self.defaults = defaults
        self.catalog = catalog
        favoriteIDs = defaults.stringArray(forKey: Self.favoritesKey)?.map(ToolID.init(rawValue:))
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

    // Until customized, follow the enabled catalog. Hiding a tool temporarily
    // does not change the user's saved order.
    var favorites: [ToolRegistration] {
        let entries = enabled
        guard entries.count > 2, let favoriteIDs else { return Array(entries.prefix(Self.favoriteLimit)) }
        var seen = Set<ToolID>()
        let pinned = favoriteIDs.compactMap { id -> ToolRegistration? in
            guard seen.insert(id).inserted else { return nil }
            return entries.first { $0.id == id }
        }
        return pinned.isEmpty ? Array(entries.prefix(1)) : Array(pinned.prefix(Self.favoriteLimit))
    }

    func toggleFavorite(_ id: ToolID) {
        guard enabled.count > 2, isEnabled(id) else { return }
        var ids = favorites.map(\.id)
        if let index = ids.firstIndex(of: id) {
            guard ids.count > 1 else { return }
            ids.remove(at: index)
        } else {
            guard ids.count < Self.favoriteLimit else { return }
            ids.append(id)
        }
        favoriteIDs = ids
        defaults.set(ids.map(\.rawValue), forKey: Self.favoritesKey)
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
