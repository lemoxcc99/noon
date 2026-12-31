// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

extension ToolRegistration {
    static func keepAwake(_ make: @escaping @MainActor () -> KeepAwakeTool) -> Self {
        ToolRegistration(
            id: .keepAwake, titleKey: "Keep Awake", symbol: "sun.max",
            summaryKey: "Prevent idle sleep while you work.",
            artwork: .sunrise, shortcutTitleKey: "Toggle Keep Awake", make: make
        )
    }
}

extension ToolRuntime {
    var keepAwake: KeepAwakeTool? { tool(.keepAwake) as? KeepAwakeTool }
}

extension KeepAwakeTool: NoonTool {
    var activityEnd: Date? { session?.end }
    var shortcutBindings: ShortcutBindings? { shortcuts }
    var settingsContent: AnyView? { AnyView(KeepAwakeSettings(tool: self)) }

    func quickActions(openSettings: @escaping () -> Void) -> AnyView {
        AnyView(KeepAwakeView(tool: self, showShortcuts: openSettings))
    }

    func contextMenuItems(in localized: AppLanguage) -> [NSMenuItem] {
        let current = session
        let title = current == nil ? localized("Start") + " · " + localized(defaultDuration.titleKey)
            : localized("Stop Keeping Awake")
        let item = ToolMenuItem(title) { [weak self] in
            // A timed session may expire while the menu is tracking a click.
            guard let self, self.session == current else { return }
            self.toggle(report: true)
        }
        return [.sectionHeader(title: localized("Keep Awake")), item]
    }
}

extension KeepAwakeTool.Feedback {
    func message(in localized: AppLanguage) -> (label: String, symbol: String) {
        switch self {
        case .started(let duration): (localized("Keep Awake") + " · " + localized(duration.titleKey), "sun.max.fill")
        case .stopped: (localized("Keep Awake is off"), "sun.max")
        case .expired: (localized("Keep Awake timer ended"), "timer")
        case .failed: (localized("Couldn’t apply Keep Awake. Try again."), "exclamationmark.circle")
        }
    }
}
