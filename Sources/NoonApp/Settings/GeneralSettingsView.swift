// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct GeneralSettingsView: View {
    @Environment(\.noonLanguage) private var localized
    let preferences: AppPreferences
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 14 : 24) {
            Text(localized("General"))
                .font(.system(size: 24, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            languageSection
            appearanceSection
        }
    }

    private func sectionTitle(_ key: String, symbol: String) -> some View {
        Label(localized(key), systemImage: symbol)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(NoonPalette.body)
            .padding(.leading, 3)
            .accessibilityAddTraits(.isHeader)
    }

    private var languageSection: some View {
        VStack(alignment: .leading, spacing: compact ? 7 : 10) {
            sectionTitle("App Language", symbol: "globe")
            VStack(spacing: 0) {
                choice(nil)
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Rectangle().fill(NoonPalette.hairline).frame(height: 0.5).padding(.horizontal, 16)
                    choice(language)
                }
            }
            .settingsGroup()
        }
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: compact ? 7 : 10) {
            sectionTitle("Appearance", symbol: "circle.lefthalf.filled")
            HStack(spacing: 14) {
                ForEach(AppTheme.allCases, id: \.self) { theme in
                    let selected = preferences.theme == theme
                    Button {
                        preferences.theme = theme
                    } label: {
                        VStack(spacing: 6) {
                            ThemePreview(theme: theme, selected: selected)
                            Text(localized(theme.titleKey))
                                .font(.system(size: 12, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? NoonPalette.accentBlue : NoonPalette.body)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("noon.theme.\(theme.rawValue)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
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
            .frame(height: compact ? 30 : 38)
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietButtonStyle())
        .padding(4)
        .accessibilityIdentifier("noon.language.\(language?.rawValue ?? "system")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
