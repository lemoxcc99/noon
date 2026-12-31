// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct ShortcutHint: View {
    @Environment(\.noonLanguage) private var localized
    let id: ToolID
    let labelKey: String
    let bindings: ShortcutBindings
    var compact = false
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
                    Keycaps(chord: chord, highlighted: hovering, compact: compact)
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
        .accessibilityIdentifier("noon.\(id.rawValue).shortcuts")
        .accessibilityLabel(localized(labelKey))
        .accessibilityValue(bindings.saved?.label(in: localized) ?? "")
        .accessibilityHint(helpText)
        .help(helpText)
    }

    private var helpText: String {
        bindings.failed ? localized("That shortcut is unavailable. Try another.") : localized("Change shortcut")
    }
}
