// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct KeepAwakeSettings: View {
    @Environment(\.noonLanguage) private var localized
    @Bindable var tool: KeepAwakeTool

    var body: some View {
        HStack(spacing: 12) {
            Text(localized("Default duration")).font(.system(size: 13.5, weight: .medium))
            Spacer(minLength: 0)
            Picker(localized("Default duration"), selection: $tool.defaultDuration) {
                ForEach(AwakeDuration.allCases, id: \.self) { duration in
                    Text(localized(duration.titleKey)).tag(duration)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: 165, alignment: .trailing)
            .accessibilityIdentifier("noon.keepAwake.defaultDuration")
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 51)
        .help(localized("Used by the switch and shortcut."))

        Rectangle().fill(NoonPalette.hairline).frame(height: 0.5).padding(.horizontal, 14)
        Toggle(isOn: $tool.startOnLaunch) {
            Text(localized("Keep awake when Noon starts"))
                .font(.system(size: 13.5, weight: .medium))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .padding(.horizontal, 16)
        .frame(minHeight: 51)
        .help(localized("Start once for the default duration when Noon opens."))
        .accessibilityIdentifier("noon.keepAwake.startOnLaunch")
    }
}
