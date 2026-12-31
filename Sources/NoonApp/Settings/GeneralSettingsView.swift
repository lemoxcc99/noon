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
            VStack(spacing: 0) {
                loginRow
                Rectangle().fill(NoonPalette.hairline).frame(height: 0.5)
                languageRow
            }
            .padding(.horizontal, 16)
            .settingsGroup()
            appearanceSection
        }
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(NoonPalette.accentBlue)
            .frame(width: 28, height: 28)
            .background(NoonPalette.accentBlue.opacity(0.11), in: RoundedRectangle(cornerRadius: 7))
            .accessibilityHidden(true)
    }

    private var loginRow: some View {
        let login = preferences.launchAtLogin
        return HStack(spacing: 10) {
            icon("power")
            VStack(alignment: .leading, spacing: 3) {
                Text(localized("Launch at Login"))
                    .font(.system(size: 13.5, weight: .medium))
                Text(loginHint)
                    .font(.system(size: 12))
                    .foregroundStyle(login.failed ? NoonPalette.accentRed : NoonPalette.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if login.requiresApproval {
                Button(localized("Open Login Items…")) { login.openSettings() }
                    .fixedSize()
            } else {
                Toggle(localized("Launch at Login"), isOn: Binding(
                    get: { login.isEnabled },
                    set: { enabled in Task { await login.setEnabled(enabled) } }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
                .disabled(!login.isAvailable || login.isUpdating)
                .accessibilityIdentifier("noon.launchAtLogin")
                .accessibilityHint(loginHint)
            }
        }
        .padding(.vertical, compact ? 9 : 14)
        .frame(minHeight: compact ? 54 : 66)
    }

    private var loginHint: String {
        let login = preferences.launchAtLogin
        if login.requiresApproval { return localized("Allow Noon in Login Items.") }
        if !login.isAvailable { return localized("Launch at login is unavailable.") }
        if login.failed { return localized("Couldn’t update the login item. Try again.") }
        return localized("Run in the menu bar without a window.")
    }

    private var languageRow: some View {
        @Bindable var preferences = preferences
        let system = localized("Follow System") + " · " + preferences.systemLanguage.displayName(in: localized)
        return HStack(spacing: 10) {
            icon("globe")
            Text(localized("App Language"))
                .font(.system(size: 13.5, weight: .medium))
                .fixedSize()
            Spacer(minLength: 0)
            Picker(localized("App Language"), selection: $preferences.languageOverride) {
                Text(verbatim: system).tag(nil as AppLanguage?)
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Text(verbatim: language.displayName(in: localized)).tag(Optional(language))
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(maxWidth: 184, alignment: .trailing)
            .accessibilityIdentifier("noon.language")
        }
        .frame(height: compact ? 48 : 58)
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: compact ? 7 : 10) {
            Text(localized("Appearance"))
                .font(.system(size: 13.5, weight: .medium))
                .accessibilityAddTraits(.isHeader)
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
        }
        .padding(.horizontal, 16)
        .padding(.vertical, compact ? 12 : 16)
        .settingsGroup()
    }
}
