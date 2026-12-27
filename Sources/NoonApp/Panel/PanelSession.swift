// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation

@MainActor
@Observable
final class PanelSession {
    let tools: ToolRuntime
    @ObservationIgnored var onResize: ((CGFloat) -> Void)?
    @ObservationIgnored var onClose: (() -> Void)?
    @ObservationIgnored var onSettings: ((SettingsDestination?) -> Void)?
    @ObservationIgnored var onQuit: (() -> Void)?

    init(tools: ToolRuntime) { self.tools = tools }

    var current: ToolRegistration? { tools.current }

    func select(_ id: ToolID) { tools.select(id) }
}
