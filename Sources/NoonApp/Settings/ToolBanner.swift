// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

enum ToolArtwork {
    case symbol
    case soundWave
    case sunrise
}

struct ToolBanner: View {
    @Environment(\.noonLanguage) private var localized
    let entry: ToolRegistration
    var compact = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        GeometryReader { proxy in
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(localized(entry.titleKey))
                        .font(.system(size: compact ? 23 : 26, weight: .semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Text(localized(entry.summaryKey))
                        .font(.system(size: 13))
                        .foregroundStyle(NoonPalette.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 24)
                .frame(width: proxy.size.width * 0.51, alignment: .leading)
                Spacer(minLength: 0)
                Image(systemName: entry.symbol)
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: compact ? 44 : 55, weight: .medium))
                    .foregroundStyle(scheme == .dark ? .white : Color(red: 0.12, green: 0.19, blue: 0.38))
                    .shadow(color: (entry.artwork == .sunrise ? Color.orange : .blue).opacity(0.16), radius: 12, y: 3)
                    .frame(width: proxy.size.width * 0.41)
                    .accessibilityHidden(true)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: compact ? 104 : 148)
        .background {
            ZStack {
                LinearGradient(
                    colors: scheme == .dark
                        ? [Color(red: 0.11, green: 0.13, blue: 0.18), Color(red: 0.11, green: 0.15, blue: 0.25)]
                        : [Color(red: 0.93, green: 0.95, blue: 0.99), Color(red: 0.84, green: 0.89, blue: 1)],
                    startPoint: .leading, endPoint: .trailing
                )
                if entry.artwork == .sunrise {
                    SunRings()
                }
                RadialGradient(colors: [(entry.artwork == .sunrise ? NoonPalette.sun : .blue).opacity(0.22), .clear],
                               center: UnitPoint(x: 0.795, y: 0.5), startRadius: 0, endRadius: 128)
                if entry.artwork == .soundWave { SoundWave() }
            }
            .accessibilityHidden(true)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(NoonPalette.hairline, lineWidth: 0.6))
    }
}

private struct SoundWave: View {
    var body: some View {
        Canvas { context, size in
            let start = size.width * 0.52
            let span = size.width - start
            let gradient = Gradient(stops: [
                .init(color: .cyan.opacity(0), location: 0.045),
                .init(color: .cyan.opacity(0.67), location: 0.27),
                .init(color: .blue.opacity(0.1), location: 0.51),
                .init(color: .indigo.opacity(0.1), location: 0.68),
                .init(color: .blue.opacity(0.58), location: 0.92),
                .init(color: .indigo.opacity(0.44), location: 1)
            ])
            let stroke = GraphicsContext.Shading.linearGradient(
                gradient, startPoint: CGPoint(x: start, y: 0), endPoint: CGPoint(x: size.width, y: 0)
            )
            for index in 0...19 {
                let t = CGFloat(index) / 19
                var path = Path()
                path.move(to: CGPoint(x: start, y: 89 - t * 28))
                path.addCurve(
                    to: CGPoint(x: start + span * 0.6, y: 74),
                    control1: CGPoint(x: start + span * 0.30, y: 32 + 145 * t),
                    control2: CGPoint(x: start + span * 0.25, y: -10 + 47 * t)
                )
                path.addCurve(
                    to: CGPoint(x: size.width, y: 60 - t * 34),
                    control1: CGPoint(x: start + span * 0.84, y: 136 + 20 * t),
                    control2: CGPoint(x: start + span * 0.86, y: 103 - 123 * t)
                )
                context.stroke(path, with: stroke, lineWidth: 0.8)
            }
        }
    }
}

private struct SunRings: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width * 0.795, y: size.height / 2)
            for index in 0..<12 {
                let t = CGFloat(index) / 11
                let radius: CGFloat = 45 + t * 76
                let ring = CGRect(x: center.x - radius, y: center.y - radius,
                                  width: radius * 2, height: radius * 2)
                context.stroke(Path(ellipseIn: ring), with: .color(NoonPalette.sun.opacity(0.58 * (1 - t))), lineWidth: 0.8)
            }
        }
    }
}
