// SPDX-License-Identifier: GPL-3.0-or-later

import NoonCore
import SwiftUI

enum MonitorMetric: CaseIterable {
    case cpu, gpu, memory

    var title: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: "Memory"
        }
    }

    @ViewBuilder var icon: some View {
        switch self {
        case .cpu: Image(systemName: "cpu")
        case .gpu: GraphicsCardIcon()
        case .memory: Image(systemName: "memorychip")
        }
    }

    var tint: Color {
        switch self {
        case .cpu: NoonPalette.accentBlue
        case .gpu: Self.teal
        case .memory: Self.purple
        }
    }

    private static let teal = NoonPalette.dynamicColor(lightHex: 0x007E70, darkHex: 0x46DBBF)
    private static let purple = NoonPalette.dynamicColor(lightHex: 0x754BC1, darkHex: 0xB39AFF)

    func usage(_ sample: SystemSample) -> Double? {
        switch self {
        case .cpu: sample.cpu
        case .gpu: sample.gpu
        case .memory: sample.memory?.fraction
        }
    }

    func percent(_ sample: SystemSample?) -> String {
        guard let sample, let value = usage(sample) else { return "—" }
        return "\(Int((value * 100).rounded()))%"
    }
}

enum MonitorText {
    static func uptime(_ seconds: TimeInterval, in localized: AppLanguage) -> String {
        let minutes = Int(seconds / 60)
        let hours = minutes / 60
        if hours >= 24 { return String(format: localized("%dd %dh"), hours / 24, hours % 24) }
        if hours > 0 { return String(format: localized("%dh %dm"), hours, minutes % 60) }
        return minutes > 0 ? String(format: localized("%d min"), minutes) : localized("< 1 min")
    }

    static func capacity(_ memory: MemoryUsage?) -> String {
        guard let memory else { return "—" }
        let unit = 1_073_741_824.0
        return String(format: "%.1f / %.0f GB", Double(memory.used) / unit, Double(memory.total) / unit)
    }
}

struct SystemMonitorView: View {
    @Environment(\.noonLanguage) private var localized
    @ViewState private var hoverAge: TimeInterval?
    let tool: SystemMonitorTool

    private var history: MonitorHistory { tool.waitingForSample ? MonitorHistory() : tool.history }
    private var current: SystemSample? { history.latest }

    var body: some View {
        let hovered = hoverAge.flatMap { history.nearest(secondsAgo: $0) }
        VStack(spacing: 12) {
            heading(hovered)
            ForEach(MonitorMetric.allCases, id: \.self) { metric in
                VStack(spacing: 6) {
                    row(metric)
                    UsageTrend(metric: metric, history: history, hovered: hovered, hoverAge: $hoverAge)
                        .frame(height: 53)
                        .accessibilityHidden(true)
                }
                separator
            }
            HStack(spacing: 6) {
                Image(systemName: "clock")
                Text(localized("System Uptime"))
                Spacer()
                Text(current.map { MonitorText.uptime($0.uptime, in: localized) } ?? "—")
                    .foregroundStyle(NoonPalette.body)
                    .monospacedDigit()
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(NoonPalette.mute)
            .accessibilityElement(children: .combine)
        }
        .lineLimit(1)
        .accessibilityIdentifier("noon.systemMonitor")
    }

    private var separator: some View {
        Rectangle().fill(NoonPalette.hairline).frame(height: 0.5)
    }

    private func heading(_ hovered: SystemSample?) -> some View {
        HStack(spacing: 0) {
            Text(localized("System Monitor"))
                .font(.system(size: 15, weight: .semibold))
                .fixedSize()
            Spacer(minLength: 6)
            Group {
                if let hovered, let current {
                    Text(hoverSummary(hovered, secondsAgo: current.uptime - hovered.uptime))
                        .font(.system(size: 10.5, weight: .medium))
                        .monospacedDigit()
                        .minimumScaleFactor(0.84)
                } else {
                    Text(localized(tool.waitingForSample ? "Sampling…" : "Usage · Last 60s"))
                        .font(.system(size: 11.5, weight: .medium))
                }
            }
            .foregroundStyle(NoonPalette.mute)
        }
        .frame(height: 20)
    }

    // Lay out the readout as one line so a long label never pushes the last value offscreen.
    private func hoverSummary(_ sample: SystemSample, secondsAgo: TimeInterval) -> AttributedString {
        var text = AttributedString(String(format: localized("%ds ago"), Int(secondsAgo.rounded())))
        for metric in MonitorMetric.allCases {
            let label = metric == .memory ? localized("RAM") : metric.title
            var value = AttributedString("\u{2002}" + label + " " + metric.percent(sample))
            value.foregroundColor = metric.tint
            text.append(value)
        }
        return text
    }

    private func row(_ metric: MonitorMetric) -> some View {
        HStack(spacing: 7) {
            metric.icon
                .foregroundStyle(metric.tint)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(localized(metric.title))
                .font(.system(size: 13.5, weight: .semibold))
            if metric == .memory, let pressure = current?.pressure, pressure != .unknown {
                pressureLabel(pressure)
            }
            Spacer(minLength: 3)
            Text(metric.percent(current))
                .font(.system(size: 21, weight: .semibold))
                .fixedSize()
                .help(localized(metric == .memory ? "Used memory as a share of physical memory." : "Current usage"))
            Rectangle().fill(NoonPalette.hairline).frame(width: 1, height: 17).padding(.horizontal, 3)
            if metric == .memory {
                Text(MonitorText.capacity(current?.memory))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(NoonPalette.body)
                    .minimumScaleFactor(0.82)
                    .frame(width: 82, alignment: .trailing)
                    .help(localized("Used / physical memory"))
            } else {
                let temperature = metric == .cpu ? current?.cpuTemperature : current?.gpuTemperature
                HStack(spacing: 4) {
                    Image(systemName: "thermometer.medium")
                        .font(.system(size: 12)).foregroundStyle(NoonPalette.mute)
                    Text(temperature.map { "\(Int($0.rounded())) °C" } ?? "—")
                        .foregroundStyle(NoonPalette.body)
                }
                .frame(width: 82, alignment: .trailing)
                .help(localized(temperature == nil ? "Temperature unavailable" : "Hottest available sensor"))
            }
        }
        .monospacedDigit()
        .font(.system(size: 14, weight: .semibold))
        .frame(height: 26)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("noon.monitor.\(metric.title)")
    }

    private func pressureLabel(_ pressure: MemoryPressure) -> some View {
        let (key, color): (String, Color) = switch pressure {
        case .normal: ("Normal", NoonPalette.accentGreen)
        case .warning: ("Elevated", NoonPalette.sun)
        case .critical: ("Critical", NoonPalette.accentRed)
        case .unknown: ("—", NoonPalette.mute)
        }
        return HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(localized(key))
                .foregroundStyle(NoonPalette.mute)
                .font(.system(size: 11, weight: .medium))
        }
        .help(localized("Memory pressure"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(localized("Memory pressure") + " " + localized(key))
    }
}

private struct GraphicsCardIcon: View {
    var body: some View {
        Path { path in
            path.addRoundedRect(in: CGRect(x: 1, y: 3, width: 14, height: 9), cornerSize: CGSize(width: 1.5, height: 1.5))
            path.move(to: CGPoint(x: 1, y: 1.5))
            path.addLine(to: CGPoint(x: 1, y: 14.5))
            for x in [3.5, 9.5] {
                path.addEllipse(in: CGRect(x: x, y: 6, width: 3, height: 3))
            }
            path.move(to: CGPoint(x: 5, y: 12))
            path.addLine(to: CGPoint(x: 5, y: 14.5))
            path.addLine(to: CGPoint(x: 10, y: 14.5))
            path.addLine(to: CGPoint(x: 10, y: 12))
        }
        .stroke(style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
        .frame(width: 16, height: 16)
    }
}
