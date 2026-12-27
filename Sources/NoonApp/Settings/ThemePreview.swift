// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Small, noninteractive versions of the settings window. Preview colors
/// stay fixed while the appearance of the surrounding controls changes.
struct ThemePreview: View {
    let theme: AppTheme
    let selected: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        ZStack {
            if theme != .dark { miniature(.light) }
            if theme == .dark {
                miniature(.dark)
            } else if theme == .system {
                miniature(.dark).clipShape(DiagonalHalf())
            }
        }
        .frame(height: 70)
        .clipShape(shape)
        .overlay(shape.strokeBorder(selected ? NoonPalette.accentBlue : NoonPalette.hairline,
                                    lineWidth: selected ? 2 : 0.75))
        .accessibilityHidden(true)
    }

    private func miniature(_ scheme: ColorScheme) -> some View {
        let dark = scheme == .dark
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 2.5) {
                    ForEach([Color.red, .yellow, .green], id: \.self) { color in
                        Circle().fill(color).frame(width: 4, height: 4)
                    }
                }
                .padding(.bottom, 2)
                Capsule().fill(NoonPalette.active).frame(width: 22, height: 4)
                Capsule().fill(NoonPalette.mute.opacity(0.48)).frame(width: 18, height: 3)
                Capsule().fill(NoonPalette.mute.opacity(0.48)).frame(width: 14, height: 3)
            }
            .padding(.horizontal, 7)
            .frame(maxHeight: .infinity)
            .background(NoonPalette.sidebar)
            VStack(alignment: .leading, spacing: 6) {
                Capsule().fill(NoonPalette.ink.opacity(0.8)).frame(width: 26, height: 4)
                VStack(alignment: .leading, spacing: 6) {
                    Capsule().fill(NoonPalette.mute.opacity(0.6)).frame(maxWidth: 42, maxHeight: 3)
                    Capsule().fill(NoonPalette.mute.opacity(0.4)).frame(width: 25, height: 3)
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(NoonPalette.ink.opacity(0.065), in: RoundedRectangle(cornerRadius: 4))
            }
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(NoonPalette.canvas)
        }
        .environment(\.colorScheme, scheme)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 5, y: 2)
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, -5)
        .background(LinearGradient(
            colors: dark
                ? [Color(red: 0.21, green: 0.31, blue: 0.51), Color(red: 0.11, green: 0.13, blue: 0.24)]
                : [Color(red: 0.75, green: 0.89, blue: 1), Color(red: 0.52, green: 0.66, blue: 0.97)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        ))
    }

    private struct DiagonalHalf: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.width * 0.68, y: 0))
                path.addLine(to: CGPoint(x: rect.maxX, y: 0))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.width * 0.32, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }
}
