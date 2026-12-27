// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct GeneralSettingsView: View {
    @Environment(\.noonLanguage) private var localized
    let preferences: AppPreferences

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(localized("General"))
                .font(.system(size: 24, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            languageSection
        }
    }

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(localized("App Language"), systemImage: "globe")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(NoonPalette.body)
                .padding(.leading, 3)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                choice(nil)
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Rectangle().fill(NoonPalette.hairline).frame(height: 0.5).padding(.horizontal, 16)
                    choice(language)
                }
            }
            .settingsGroup()
            Text(localized("Changes apply immediately to Noon only."))
                .font(.system(size: 12))
                .foregroundStyle(NoonPalette.mute)
                .padding(.leading, 3)
        }
    }

    private func choice(_ language: AppLanguage?) -> some View {
        let selected = preferences.languageOverride == language
        let title = language?.displayName(in: localized) ?? localized("Follow System")
        return Button {
            preferences.languageOverride = language
        } label: {
            HStack(spacing: 10) {
                Text(verbatim: title)
                    .font(.system(size: 13.5, weight: selected ? .medium : .regular))
                    .foregroundStyle(NoonPalette.ink)
                Spacer()
                if language == nil {
                    Text(verbatim: preferences.systemLanguage.displayName(in: localized))
                        .font(.system(size: 12))
                        .foregroundStyle(NoonPalette.mute)
                }
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(NoonPalette.accentBlue)
                    .frame(width: 16)
                    .opacity(selected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietButtonStyle())
        .padding(4)
        .accessibilityIdentifier("noon.language.\(language?.rawValue ?? "system")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
