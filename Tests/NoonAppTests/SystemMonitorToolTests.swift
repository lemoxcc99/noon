// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import NoonCore
import Synchronization
import Testing
@testable import NoonApp

private func sample(_ time: TimeInterval, cpu: Double? = 0.2) -> SystemSample {
    SystemSample(uptime: time, cpu: cpu, gpu: 0, cpuTemperature: nil, gpuTemperature: nil,
                 memory: MemoryUsage(used: 19, total: 64), pressure: .normal)
}

@MainActor
struct SystemMonitorToolTests {
    @Test("History covers sixty seconds and never bridges a break, a clock reset, or a hidden panel")
    func history() {
        var history = MonitorHistory()
        for t in 0...99 { history.append(sample(Double(t)), restarting: t == 0) }
        #expect(history.entries.count == 61)
        #expect(history.nearest(secondsAgo: 60)?.uptime == 39)
        #expect(history.nearest(secondsAgo: 20.2)?.uptime == 79)
        #expect(history.nearest(secondsAgo: 61) == nil)
        #expect(history.entries.last?.startsSegment == false)
        history.append(sample(100), restarting: true)
        #expect(history.entries.last?.startsSegment == true)
        history.append(sample(112, cpu: nil), restarting: false)
        #expect(history.entries.last?.startsSegment == true)
        #expect(history.nearest(secondsAgo: 4) == nil)
        #expect(history.nearest(secondsAgo: 12)?.uptime == 100)
        #expect(MonitorMetric.cpu.percent(history.nearest(secondsAgo: 0)) == "—")
        #expect(MonitorMetric.gpu.percent(history.latest) == "0%")
        #expect(MonitorMetric.memory.percent(history.latest) == "30%")
        history.append(sample(175), restarting: false)
        #expect(history.entries.count == 1)
        history.append(sample(2), restarting: false)
        #expect(history.entries.count == 1 && history.latest?.uptime == 2)
    }

    @Test("Uptime is the system's age and memory units match the physical capacity")
    func labels() {
        #expect(MonitorText.uptime(27 * 86_400 + 20 * 3600 + 2, in: .simplifiedChinese) == "27 天 20 小时")
        #expect(MonitorText.uptime(90_000, in: .english) == "1d 1h")
        #expect(MonitorText.uptime(3900, in: .english) == "1h 5m")
        #expect(MonitorText.uptime(659, in: .simplifiedChinese) == "10 分钟")
        #expect(MonitorText.uptime(59, in: .english) == "< 1 min")
        #expect(MonitorText.capacity(nil) == "—")
        #expect(MonitorText.capacity(MemoryUsage(used: 19 << 30, total: 64 << 30)) == "19.0 / 64 GB")
    }

    @Test("Menu, directory, sleep and disable drive a single foreground-only sampling task")
    func lifecycle() async throws {
        let f = ToolFixture()
        let calls = Mutex<[Bool]>([])
        let monitor = SystemMonitorTool { restart in
            let n = calls.withLock { calls in calls.append(restart); return calls.count }
            return sample(TimeInterval(n))
        }
        let tools = ToolRuntime(defaults: f.defaults, catalog: [
            .listeningModes(f.makeTool), .systemMonitor { monitor }
        ])
        defer { tools.shutdown(); f.cleanup() }
        let session = PanelSession(tools: tools)
        func waitForReading() async throws {
            for _ in 0..<100 where monitor.waitingForSample {
                try await Task.sleep(for: .milliseconds(5))
            }
            try #require(!monitor.waitingForSample)
        }
        tools.applicationDidLaunch()
        tools.setPanelVisible(true)
        #expect(!monitor.isSampling && !monitor.isEngaged)
        #expect(monitor.shortcutBindings == nil)
        session.select(.systemMonitor)
        monitor.setPanelVisible(true)
        try await waitForReading()
        #expect(calls.withLock { $0 } == [true])
        session.openDirectory()
        #expect(!monitor.isSampling)
        let directory = try #require(session.directory)
        for term in ["CPU", "gpu", "内存", "温度", "System Monitor", "系统监控", "uptime"] {
            directory.query = term
            #expect(directory.entries.map(\.id) == [.systemMonitor])
        }
        session.closeDirectory()
        try await waitForReading()
        #expect(monitor.history.entries.count == 2)
        #expect(monitor.history.entries.last?.startsSegment == true)
        monitor.willSleep(Notification(name: NSWorkspace.willSleepNotification))
        #expect(monitor.history.latest == nil && !monitor.isSampling)
        monitor.didWake(Notification(name: NSWorkspace.didWakeNotification))
        try await waitForReading()
        #expect(calls.withLock { $0 } == [true, true, true])
        tools.setPanelVisible(false)
        #expect(!monitor.isSampling)
        monitor.willSleep(Notification(name: NSWorkspace.willSleepNotification))
        monitor.didWake(Notification(name: NSWorkspace.didWakeNotification))
        #expect(!monitor.isSampling)
        tools.setPanelVisible(true)
        try await waitForReading()
        session.select(.listeningModes)
        #expect(!monitor.isSampling)
        session.select(.systemMonitor)
        tools.setEnabled(false, for: .systemMonitor)
        #expect(!monitor.isSampling && monitor.history.entries.isEmpty)
        #expect(tools.current?.id == .listeningModes)
    }

    @Test("Closing the panel discards an in-flight measurement")
    func staleSample() async throws {
        let started = Mutex(false)
        let finished = Mutex(false)
        let monitor = SystemMonitorTool { _ in
            started.withLock { $0 = true }
            try? await Task.sleep(for: .seconds(1))
            finished.withLock { $0 = true }
            return sample(42)
        }
        defer { monitor.stop() }
        monitor.setPanelVisible(true)
        for _ in 0..<100 where !started.withLock({ $0 }) { try await Task.sleep(for: .milliseconds(5)) }
        try #require(started.withLock { $0 })
        monitor.setPanelVisible(false)
        for _ in 0..<100 where !finished.withLock({ $0 }) { try await Task.sleep(for: .milliseconds(5)) }
        #expect(finished.withLock { $0 })
        #expect(monitor.history.entries.isEmpty && monitor.waitingForSample)
    }
}
