// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import NoonCore

extension ToolID {
    static let listeningModes = ToolID(rawValue: "listeningModes")
}

extension ToolRegistration {
    static func listeningModes(_ make: @escaping @MainActor () -> ListeningModesTool) -> Self {
        ToolRegistration(
            id: .listeningModes, title: localized("Listening Modes"), symbol: "headphones",
            summary: localized("Toggle noise cancellation and transparency in one step."),
            artwork: .soundWave, shortcutTitle: localized("Switch between modes"), make: make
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
    func contextMenuItems() -> [NSMenuItem] {
        let status = menuStatus()
        var items = [NSMenuItem.sectionHeader(title: status.device?.displayName ?? localized("Listening Modes"))]
        if let issue = status.issue {
            let note = NSMenuItem(title: issue.message, action: nil, keyEquivalent: "")
            note.isEnabled = false
            items.append(note)
        } else if let device = status.device {
            for command in [ListeningCommand.noiseCancellation, .transparency] {
                let item = ToolMenuItem(command.title) { [weak self] in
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
