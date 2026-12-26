// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct ShortcutRow: View {
    let session: SettingsSession
    let entry: ToolRegistration
    let bindings: ShortcutBindings
    let showTool: Bool

    @HoverState private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                if showTool {
                    Image(systemName: entry.symbol).font(.system(size: 18)).frame(width: 26)
                }
                VStack(alignment: .leading, spacing: 4) {
                    if showTool {
                        Text(entry.title).font(.system(size: 13.5, weight: .medium))
                    }
                    Text(entry.shortcutTitle ?? entry.title)
                        .font(.system(size: showTool ? 12 : 13))
                        .foregroundStyle(showTool ? NoonPalette.mute : NoonPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                recorder
                if bindings.recording || bindings.saved != nil {
                    Button {
                        if bindings.recording { bindings.cancelRecording() } else { bindings.clear() }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .semibold))
                            .frame(width: 24, height: 26)
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityIdentifier("noon.record.clear")
                    .accessibilityLabel(bindings.recording ? localized("Cancel") : localized("Remove shortcut"))
                    .help(bindings.recording ? localized("Cancel") : localized("Remove shortcut"))
                }
            }
            .frame(minHeight: showTool ? 70 : 60)
            if let hint {
                Text(hint)
                    .font(.system(size: 12))
                    .foregroundStyle(bindings.issue != nil || bindings.failed ? NoonPalette.accentRed : NoonPalette.mute)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 13)
            }
            if let initial = bindings.defaultKey, bindings.saved != initial, !bindings.recording {
                Button {
                    session.cancelRecording()
                    bindings.bind(initial)
                } label: {
                    Text(localized("Restore Default") + "  " + initial.label)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(NoonPalette.accentBlue)
                        .frame(minHeight: 22)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 10)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
    }

    private var recorder: some View {
        Button { session.record(bindings) } label: {
            Group {
                if bindings.recording || bindings.saved == nil {
                    Text(bindings.recording ? localized("Press keys…") : localized("Record"))
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 28)
                        .background(NoonPalette.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(
                            bindings.recording ? NoonPalette.accentBlue : .clear, lineWidth: 1.5))
                } else if let chord = bindings.saved {
                    Keycaps(chord: chord, large: true, highlighted: hovering)
                }
            }
            .frame(minHeight: 34)
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(localized("Change shortcut"))
        .accessibilityIdentifier("noon.record.toggle")
        .accessibilityLabel(entry.shortcutTitle ?? entry.title)
        .accessibilityValue(bindings.recording ? localized("Press keys…") : bindings.saved?.label ?? localized("Record"))
    }

    private var hint: String? {
        if bindings.issue == .invalid { return localized("Use ⌃ or ⌘ and a non-reserved key.") }
        if bindings.issue == .conflict || bindings.failed { return localized("That shortcut is unavailable. Try another.") }
        if bindings.recording { return localized("Include ⌃ or ⌘. Esc cancels, and Delete clears.") }
        return nil
    }
}
