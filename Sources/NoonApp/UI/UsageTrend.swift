// SPDX-License-Identifier: GPL-3.0-or-later

import NoonCore
import SwiftUI

struct UsageTrend: View {
    let metric: MonitorMetric
    let history: MonitorHistory
    let hovered: SystemSample?
    @Binding var hoverAge: TimeInterval?

    var body: some View {
        GeometryReader { proxy in
            let plot = CGRect(origin: .zero, size: proxy.size).insetBy(dx: 3.5, dy: 3.5)
            Canvas { context, _ in
                for y in [plot.minY, plot.midY, plot.maxY] {
                    var guide = Path()
                    guide.move(to: CGPoint(x: plot.minX, y: y))
                    guide.addLine(to: CGPoint(x: plot.maxX, y: y))
                    let style = StrokeStyle(lineWidth: 0.7, dash: y == plot.maxY ? [] : [2, 3])
                    context.stroke(guide, with: .color(NoonPalette.mute.opacity(0.32)), style: style)
                }

                guard let latest = history.latest else { return }
                func x(_ sample: SystemSample) -> CGFloat {
                    plot.maxX - (latest.uptime - sample.uptime) / MonitorHistory.duration * plot.width
                }
                func point(_ sample: SystemSample) -> CGPoint? {
                    guard let value = metric.usage(sample) else { return nil }
                    return CGPoint(x: x(sample), y: plot.maxY - value * plot.height)
                }
                let color = metric.tint
                let fill = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [color.opacity(0.33), color.opacity(0.015)]),
                    startPoint: CGPoint(x: 0, y: plot.minY), endPoint: CGPoint(x: 0, y: plot.maxY)
                )
                var segment: [CGPoint] = []
                func finishSegment() {
                    guard let first = segment.first, let last = segment.last else { return }
                    if segment.count == 1 {
                        context.fill(dot(first, radius: 1.3), with: .color(color))
                    } else {
                        var line = Path()
                        line.addLines(segment)
                        var area = line
                        area.addLine(to: CGPoint(x: last.x, y: plot.maxY))
                        area.addLine(to: CGPoint(x: first.x, y: plot.maxY))
                        area.closeSubpath()
                        context.fill(area, with: fill)
                        context.stroke(line, with: .color(color),
                                       style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    }
                    segment.removeAll(keepingCapacity: true)
                }
                for entry in history.entries {
                    let position = point(entry.sample)
                    if entry.startsSegment || position == nil { finishSegment() }
                    if let position { segment.append(position) }
                }
                finishSegment()
                if let hovered {
                    var cursor = Path()
                    cursor.move(to: CGPoint(x: x(hovered), y: plot.minY))
                    cursor.addLine(to: CGPoint(x: x(hovered), y: plot.maxY))
                    context.stroke(cursor, with: .color(NoonPalette.mute.opacity(0.75)), lineWidth: 0.8)
                }
                if let selected = point(hovered ?? latest) {
                    context.fill(dot(selected, radius: 3.5), with: .color(NoonPalette.panel))
                    context.fill(dot(selected, radius: 2.5), with: .color(color))
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    let fraction = (plot.maxX - location.x) / max(1, plot.width)
                    hoverAge = max(0, min(1, fraction)) * MonitorHistory.duration
                case .ended:
                    hoverAge = nil
                }
            }
        }
    }

    private nonisolated func dot(_ p: CGPoint, radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
    }
}
