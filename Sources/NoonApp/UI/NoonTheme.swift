// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

enum NoonPalette {
    static let canvas = dynamicColor(lightHex: 0xFBFBFD, darkHex: 0x111216)
    static let sidebar = dynamicColor(lightHex: 0xF0F1F5, darkHex: 0x191A1F)
    static let surface = dynamicColor(lightHex: 0xFFFFFF, darkHex: 0x1C1E24)
    static let panel = dynamicColor(lightHex: 0xFCFCFE, darkHex: 0x1B1D22)
    static let track = dynamicColor(lightHex: 0xE9EBF0, darkHex: 0x101115)
    static let active = dynamicColor(lightHex: 0x0964D2, darkHex: 0x1467CF)
    static let hairline = dynamicColor(lightHex: 0x121725, darkHex: 0xFFFFFF, lightAlpha: 0.1, darkAlpha: 0.09)

    static let ink = dynamicColor(lightHex: 0x111214, darkHex: 0xF4F4F6)
    static let body = dynamicColor(lightHex: 0x34363B, darkHex: 0xCDCDCD)
    static let mute = dynamicColor(lightHex: 0x60636C, darkHex: 0xA0A4B1)

    static let accentBlue = dynamicColor(lightHex: 0x0A74DA, darkHex: 0x57C1FF)
    static let accentGreen = dynamicColor(lightHex: 0x1B8A57, darkHex: 0x59D499)
    static let sun = dynamicColor(lightHex: 0xC76800, darkHex: 0xFFBD55)
    static let accentRed = dynamicColor(lightHex: 0xD63638, darkHex: 0xFF6161)

    static func dynamicColor(
        lightHex: UInt32,
        darkHex: UInt32,
        lightAlpha: CGFloat = 1.0,
        darkAlpha: CGFloat = 1.0
    ) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let bestMatch = appearance.bestMatch(from: [.darkAqua, .aqua])
                if bestMatch == .darkAqua {
                    return nsColor(hex: darkHex, alpha: darkAlpha)
                }
                return nsColor(hex: lightHex, alpha: lightAlpha)
            }
        )
    }

    private static func nsColor(hex: UInt32, alpha: CGFloat) -> NSColor {
        let red = CGFloat((hex >> 16) & 0xFF) / 255.0
        let green = CGFloat((hex >> 8) & 0xFF) / 255.0
        let blue = CGFloat(hex & 0xFF) / 255.0
        return NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

struct NoonMarkView: View {
    let size: CGFloat

    var body: some View {
        NoonMark()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

// The two outlines from assets/brand/noon/noon.svg, drawn at the actual window scale.
private struct NoonMark: Shape {
    func path(in rect: CGRect) -> Path {
        var mark = Path()
        mark.move(to: CGPoint(x: 44.12, y: 32.66))
        mark.addCurve(to: CGPoint(x: 29.67, y: 51.2), control1: CGPoint(x: 35.81, y: 34.74), control2: CGPoint(x: 29.67, y: 42.25))
        mark.addCurve(to: CGPoint(x: 48.8, y: 70.33), control1: CGPoint(x: 29.67, y: 61.77), control2: CGPoint(x: 38.24, y: 70.33))
        mark.addCurve(to: CGPoint(x: 67.34, y: 55.89), control1: CGPoint(x: 57.75, y: 70.33), control2: CGPoint(x: 65.27, y: 64.19))
        mark.addLine(to: CGPoint(x: 87.25, y: 55.89))
        mark.addCurve(to: CGPoint(x: 48.8, y: 89.95), control1: CGPoint(x: 84.96, y: 75.08), control2: CGPoint(x: 68.62, y: 89.95))
        mark.addCurve(to: CGPoint(x: 10.05, y: 51.2), control1: CGPoint(x: 27.4, y: 89.95), control2: CGPoint(x: 10.05, y: 72.6))
        mark.addCurve(to: CGPoint(x: 44.12, y: 12.76), control1: CGPoint(x: 10.05, y: 31.39), control2: CGPoint(x: 24.92, y: 15.05))
        mark.closeSubpath()
        mark.move(to: CGPoint(x: 91.55, y: 42.2))
        mark.addLine(to: CGPoint(x: 71.66, y: 42.2))
        mark.addCurve(to: CGPoint(x: 57.8, y: 28.36), control1: CGPoint(x: 69.96, y: 35.4), control2: CGPoint(x: 64.6, y: 30.05))
        mark.addLine(to: CGPoint(x: 57.8, y: 8.45))
        mark.addCurve(to: CGPoint(x: 91.55, y: 42.2), control1: CGPoint(x: 75.45, y: 10.56), control2: CGPoint(x: 89.45, y: 24.55))
        mark.closeSubpath()
        return mark.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / 100, y: rect.height / 100))
    }
}

// The property wrapper also builds on Command Line Tools without the SwiftUI macro plug-in.
typealias ViewState<Value> = State<Value>
typealias HoverState = ViewState<Bool>

struct Keycaps: View {
    @Environment(\.noonLanguage) private var localized
    let chord: KeyChord
    var large = false
    var highlighted = false
    var compact = false

    var body: some View {
        let size: CGFloat = large ? 24 : 18
        let labels = chord.keyLabels(in: localized)
        HStack(spacing: large ? 4 : 3) {
            ForEach(compact && labels.count > 3 ? [labels.joined()] : labels, id: \.self) { key in
                Text(verbatim: key)
                    .offset(y: key == "⌃" ? 1.5 : 0)
                    .padding(.horizontal, key.count == 1 ? 0 : 5)
                    .frame(minWidth: size)
                    .frame(height: size)
                    .background(NoonPalette.ink.opacity(highlighted ? 0.13 : 0.067),
                                in: RoundedRectangle(cornerRadius: large ? 6 : 4))
                    .overlay(RoundedRectangle(cornerRadius: large ? 6 : 4)
                        .strokeBorder(NoonPalette.hairline, lineWidth: 0.5))
            }
        }
        .font(.system(size: large ? 12.5 : 10.5, weight: .medium))
        .foregroundStyle(highlighted ? NoonPalette.ink : NoonPalette.body)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chord.label(in: localized))
    }
}

struct QuietButtonStyle: ButtonStyle {
    var active = false

    func makeBody(configuration: Configuration) -> some View {
        ButtonContent(configuration: configuration, active: active)
    }

    private struct ButtonContent: View {
        let configuration: Configuration
        let active: Bool
        @HoverState private var hovering = false

        var body: some View {
            configuration.label
                .foregroundStyle(active || hovering ? NoonPalette.ink : NoonPalette.mute)
                .background(NoonPalette.ink.opacity(configuration.isPressed ? 0.13 : (active ? 0.085 : hovering ? 0.055 : 0)),
                            in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}
