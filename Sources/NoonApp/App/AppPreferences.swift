// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation
import Observation
import SwiftUI

enum AppTheme: String, CaseIterable, Sendable {
    case system, light, dark

    var titleKey: String {
        switch self {
        case .system: "Follow System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    @MainActor var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

enum AppLanguage: String, CaseIterable, Sendable {
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    func displayName(in localized: AppLanguage) -> String {
        switch self {
        case .simplifiedChinese: localized("Simplified Chinese")
        case .english: "English"
        }
    }

    static func matching(_ preferences: [String]) -> Self {
        for identifier in preferences {
            switch Locale.Language(identifier: identifier).languageCode?.identifier {
            case "zh": return .simplifiedChinese
            case "en": return .english
            default: continue
            }
        }
        return .english
    }

    // English source keys are also the fallback. Never ask the system-selected
    // bundle to resolve an explicit English choice on a Chinese Mac.
    private static let translations: [Self: Bundle] = {
        var result: [Self: Bundle] = [:]
        for language in allCases where language != .english {
            result[language] = language.translationBundle(in: .noonResources)
        }
        return result
    }()

    func translationBundle(in resources: Bundle) -> Bundle? {
        // Native SwiftPM emits zh-hans.lproj while Swift Build preserves zh-Hans.lproj.
        guard let name = resources.localizations.first(where: {
            $0.caseInsensitiveCompare(rawValue) == .orderedSame
        }), let url = resources.url(forResource: name, withExtension: "lproj") else { return nil }
        return Bundle(url: url)
    }

    func callAsFunction(_ key: String) -> String {
        Self.translations[self]?.localizedString(forKey: key, value: key, table: nil) ?? key
    }
}

@MainActor
@Observable
final class AppPreferences {
    private let defaults: UserDefaults
    let launchAtLogin: LaunchAtLogin
    private static let languageKey = "app.language"
    private static let themeKey = "app.theme"
    @ObservationIgnored var onLanguageChange: ((AppLanguage) -> Void)?
    @ObservationIgnored var onThemeChange: ((AppTheme) -> Void)?

    var theme: AppTheme {
        didSet {
            guard oldValue != theme else { return }
            defaults.set(theme == .system ? nil : theme.rawValue, forKey: Self.themeKey)
            onThemeChange?(theme)
        }
    }

    private(set) var systemLanguage: AppLanguage
    // No override means future system language changes should apply as well.
    var languageOverride: AppLanguage? {
        didSet {
            guard oldValue != languageOverride else { return }
            defaults.set(languageOverride?.rawValue, forKey: Self.languageKey)
            if (oldValue ?? systemLanguage) != language { onLanguageChange?(language) }
        }
    }

    var language: AppLanguage { languageOverride ?? systemLanguage }

    init(
        defaults: UserDefaults, preferredLanguages: [String] = Locale.preferredLanguages,
        loginItem: any LoginItemService = SystemLoginItem()
    ) {
        self.defaults = defaults
        launchAtLogin = LaunchAtLogin(service: loginItem)
        theme = defaults.string(forKey: Self.themeKey).flatMap(AppTheme.init(rawValue:)) ?? .system
        systemLanguage = .matching(preferredLanguages)
        languageOverride = defaults.string(forKey: Self.languageKey).flatMap(AppLanguage.init(rawValue:))
    }

    func refreshSystemLanguage(_ preferences: [String] = Locale.preferredLanguages) {
        let resolved = AppLanguage.matching(preferences)
        guard resolved != systemLanguage else { return }
        systemLanguage = resolved
        if languageOverride == nil { onLanguageChange?(resolved) }
    }
}

private struct LanguageKey: EnvironmentKey {
    static let defaultValue = AppLanguage.matching(Locale.preferredLanguages)
}

extension EnvironmentValues {
    var noonLanguage: AppLanguage {
        get { self[LanguageKey.self] }
        set { self[LanguageKey.self] = newValue }
    }
}
