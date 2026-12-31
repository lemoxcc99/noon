// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation

@MainActor
@Observable
final class PanelSession {
    let tools: ToolRuntime
    @ObservationIgnored var onResize: ((CGFloat) -> Void)?
    private(set) var directory: ToolDirectory?
    @ObservationIgnored var onSettings: ((SettingsDestination?) -> Void)?
    @ObservationIgnored var onQuit: (() -> Void)?

    init(tools: ToolRuntime) { self.tools = tools }

    var current: ToolRegistration? { tools.current }

    func select(_ id: ToolID) {
        tools.select(id)
        closeDirectory()
    }

    func openDirectory() {
        guard directory == nil, tools.enabled.count > 1 else { return }
        // The selected tool no longer needs live UI updates. Its task keeps running.
        tools.setPanelVisible(false)
        directory = ToolDirectory(tools: tools)
    }

    func closeDirectory(resume: Bool = true) {
        guard directory != nil else { return }
        directory = nil
        if resume { tools.setPanelVisible(true) }
    }

    func escapeDirectory() {
        if let directory, !directory.query.isEmpty {
            directory.query = ""
        } else {
            closeDirectory()
        }
    }
}

@MainActor
@Observable
final class ToolDirectory {
    let tools: ToolRuntime
    var query = "" { didSet { cursor = 0 } }
    private var cursor = 0

    init(tools: ToolRuntime) { self.tools = tools }

    var entries: [ToolRegistration] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = tools.enabled.filter { entry in
            term.isEmpty || AppLanguage.allCases.contains { language in
                language(entry.titleKey).localizedCaseInsensitiveContains(term)
                    || language(entry.summaryKey).localizedCaseInsensitiveContains(term)
            }
        }
        return matches.sorted { lhs, rhs in
            isRunning(lhs) && !isRunning(rhs)
        }
    }

    func isRunning(_ entry: ToolRegistration) -> Bool { tools.tool(entry.id)?.isEngaged == true }

    var highlighted: ToolID? {
        let matches = entries
        return matches.indices.contains(cursor) ? matches[cursor].id : matches.first?.id
    }

    func move(by step: Int) {
        let count = entries.count
        guard count > 0 else { return }
        cursor = ((cursor < count ? cursor : 0) + count + step) % count
    }
}
