// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import NoonCore
import Observation
import SwiftUI

extension ToolID {
    static let systemMonitor = ToolID(rawValue: "systemMonitor")
}

extension ToolRegistration {
    static func systemMonitor(_ make: @escaping @MainActor () -> SystemMonitorTool) -> Self {
        ToolRegistration(
            id: .systemMonitor, titleKey: "System Monitor", symbol: "cpu",
            summaryKey: "CPU and GPU load, temperatures, memory and uptime.", make: make
        )
    }
}

extension ToolRuntime {
    var systemMonitor: SystemMonitorTool? { tool(.systemMonitor) as? SystemMonitorTool }
}

@MainActor
@Observable
final class SystemMonitorTool: NSObject, NoonTool {
    typealias Read = @Sendable (_ restarting: Bool) async -> SystemSample
    @ObservationIgnored private let read: Read
    @ObservationIgnored private var polling: Task<Void, Never>?
    @ObservationIgnored private var visible = false
    @ObservationIgnored private var sleeping = false
    private(set) var history = MonitorHistory()
    private(set) var waitingForSample = true

    var isSampling: Bool { polling != nil }

    init(read: Read? = nil) {
        let sampler = SystemSampler()
        self.read = read ?? { await sampler.sample(restarting: $0) }
        super.init()
    }

    func quickActions(openSettings: @escaping () -> Void) -> AnyView {
        AnyView(SystemMonitorView(tool: self))
    }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    func stop() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        setPanelVisible(false)
        history = MonitorHistory()
    }

    func setPanelVisible(_ visible: Bool) {
        self.visible = visible
        updatePolling()
    }

    @objc func willSleep(_ notification: Notification) {
        sleeping = true
        updatePolling()
        history = MonitorHistory()
    }

    @objc func didWake(_ notification: Notification) {
        sleeping = false
        updatePolling()
    }

    private func updatePolling() {
        guard visible && !sleeping else {
            polling?.cancel()
            polling = nil
            waitingForSample = true
            return
        }
        guard polling == nil else { return }
        polling = Task { [weak self, read] in
            var initial = true
            while !Task.isCancelled {
                let sample = await read(initial)
                guard let self, !Task.isCancelled else { return }
                self.history.append(sample, restarting: initial)
                self.waitingForSample = false
                initial = false
                do {
                    try await Task.sleep(for: .seconds(1), tolerance: .milliseconds(35))
                } catch { return }
            }
        }
    }
}
