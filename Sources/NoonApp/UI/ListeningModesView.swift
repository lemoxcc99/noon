// SPDX-License-Identifier: GPL-3.0-or-later

import NoonCore
import SwiftUI

extension ListeningModesTool {
    var shortcutBindings: ShortcutBindings? { shortcuts }

    func quickActions(openSettings: @escaping () -> Void) -> AnyView {
        AnyView(ListeningModesView(tool: self, showShortcuts: openSettings))
    }
}

struct ListeningModesView: View {
    @Environment(\.noonLanguage) private var localized
    let tool: ListeningModesTool
    let showShortcuts: () -> Void
    private var status: ListeningStatus { tool.status }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 11) {
                Image(systemName: "headphones")
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 24, weight: .medium))
                    .frame(width: 32)
                    .accessibilityHidden(true)
                if status.issue == nil, let device = status.device {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: device.panelName(in: localized))
                            .font(.system(size: 14, weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .help(device.displayName(in: localized))
                            .accessibilityLabel(device.displayName(in: localized))
                        statusLine(device)
                    }
                } else {
                    Text(localized(status.detailKey))
                        .font(.system(size: 12.5, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                ShortcutHint(bindings: tool.shortcuts, action: showShortcuts)
            }
            .padding(.trailing, 29)
            .frame(minHeight: 36)

            if let device = status.device, status.issue == nil {
                let highlighted = tool.pending.flatMap { try? $0.target(for: device) } ?? device.mode
                HStack(spacing: 3) {
                    modeButton(.noiseCancellation, device: device, selected: highlighted == .noiseCancellation)
                    modeButton(.transparency, device: device, selected: highlighted == .transparency)
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: highlighted)
                .padding(3)
                .background(NoonPalette.track, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    @ViewBuilder private func statusLine(_ device: ListeningDevice) -> some View {
        if let failure = tool.failure {
            Text(localized(failure.messageKey))
                .font(.system(size: 11.5))
                .foregroundStyle(NoonPalette.accentRed)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            let active = device.mode == .noiseCancellation || device.mode == .transparency
            HStack(spacing: 5) {
                Circle().fill(tool.pending == nil ? NoonPalette.accentGreen : NoonPalette.mute)
                    .frame(width: 5, height: 5)
                Text(tool.pending != nil ? localized("Switching…") : (active ? localized("Connected") : localized(device.mode.titleKey)))
                    .font(.system(size: 11.5))
                    .foregroundStyle(NoonPalette.mute)
            }
        }
    }

    private func modeButton(_ command: ListeningCommand, device: ListeningDevice, selected: Bool) -> some View {
        let confirmed = selected && tool.pending == nil
        return Button {
            tool.perform(command, expecting: device.id)
        } label: {
            HStack(spacing: 0) {
                Spacer(minLength: 8)
                Image(systemName: command.symbol).font(.system(size: 13.5, weight: .medium))
                    .padding(.trailing, 5)
                Text(localized(command.titleKey))
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.90)
                // Keep a clear lane for the checkmark, even before the device confirms.
                Spacer(minLength: 22)
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .overlay(alignment: .trailing) {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.trailing, 8)
                    .opacity(confirmed ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(ModeButtonStyle(selected: selected, selection: selection))
        .disabled(!status.allows(command))
        .accessibilityIdentifier("noon.listeningModes.\(command.rawValue)")
        .accessibilityLabel(localized(command.titleKey))
        .accessibilityValue(selected && !confirmed ? localized("Switching…") : "")
        .accessibilityAddTraits(confirmed ? .isSelected : [])
    }
}

private struct ModeButtonStyle: ButtonStyle {
    let selected: Bool
    let selection: Namespace.ID
    @Environment(\.isEnabled) private var enabled
    @HoverState private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected ? Color.white : hovering ? NoonPalette.ink : NoonPalette.mute)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(NoonPalette.active)
                        .overlay(RoundedRectangle(cornerRadius: 9).fill(
                            LinearGradient(colors: [.white.opacity(0.06), .black.opacity(0.025)],
                                           startPoint: .top, endPoint: .bottom)
                        ))
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
                        .matchedGeometryEffect(id: "mode", in: selection)
                } else if hovering || configuration.isPressed {
                    RoundedRectangle(cornerRadius: 9).fill(NoonPalette.ink.opacity(0.06))
                }
            }
            .opacity(enabled || selected ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .onHover { hovering = $0 }
    }
}

private struct ShortcutHint: View {
    @Environment(\.noonLanguage) private var localized
    let bindings: ShortcutBindings
    let action: () -> Void
    @HoverState private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if bindings.failed {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(NoonPalette.accentRed)
                }
                if let chord = bindings.saved {
                    Keycaps(chord: chord, highlighted: hovering)
                } else {
                    Text(localized("Shortcut"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(NoonPalette.mute)
                }
            }
            .frame(minHeight: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { hovering = $0 }
        .accessibilityIdentifier("noon.listeningModes.shortcuts")
        .accessibilityLabel(localized("Listening Modes Shortcut"))
        .accessibilityValue(bindings.saved?.label(in: localized) ?? "")
        .accessibilityHint(helpText)
        .help(helpText)
    }

    private var helpText: String {
        bindings.failed ? localized("That shortcut is unavailable. Try another.") : localized("Change shortcut")
    }
}
