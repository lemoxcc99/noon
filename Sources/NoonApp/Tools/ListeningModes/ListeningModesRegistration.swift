// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import NoonCore

extension ToolID {
    static let listeningModes = ToolID(rawValue: "listeningModes")
}

extension ToolRegistration {
    static func listeningModes(_ make: @escaping @MainActor () -> ListeningModesTool) -> Self {
        ToolRegistration(
            id: .listeningModes, titleKey: "Listening Modes", symbol: "headphones",
            summaryKey: "Toggle noise cancellation and transparency in one step.",
            artwork: .soundWave, shortcutTitleKey: ListeningCommand.toggle.titleKey, make: make
        )
    }
}

extension ToolRuntime {
    var listeningModes: ListeningModesTool? { tool(.listeningModes) as? ListeningModesTool }
}

extension ShortcutBindings {
    convenience init(defaults: UserDefaults, registry: any HotKeyRegistering) {
        self.init(defaults: defaults, registry: registry, toolID: .listeningModes, defaultKey: .defaultToggle)
    }
}

extension ListeningModesTool {
    func contextMenuItems(in localized: AppLanguage) -> [NSMenuItem] {
        let status = menuStatus()
        var items = [NSMenuItem.sectionHeader(title: status.device?.displayName(in: localized) ?? localized("Listening Modes"))]
        if let issue = status.issue {
            let note = NSMenuItem(title: localized(issue.messageKey), action: nil, keyEquivalent: "")
            note.isEnabled = false
            items.append(note)
        } else if let device = status.device {
            for command in [ListeningCommand.noiseCancellation, .transparency] {
                let item = ToolMenuItem(localized(command.titleKey)) { [weak self] in
                    self?.perform(command, expecting: device.id)
                }
                item.isEnabled = pending == nil && status.allows(command)
                item.state = device.mode == command.mode ? .on : .off
                items.append(item)
            }
        }
        return items
    }
}
