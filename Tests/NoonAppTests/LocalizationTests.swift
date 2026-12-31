// SPDX-License-Identifier: GPL-3.0-or-later

import Carbon.HIToolbox
import Foundation
import NoonCore
import Testing
@testable import NoonApp

@MainActor
struct LocalizationTests {
    @Test("Appearance defaults to the system, restores explicit choices and clears the override")
    func appearancePreference() {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        let defaults = fixture.defaults
        let preferences = AppPreferences(defaults: defaults)
        preferences.languageOverride = .english
        var changes: [AppTheme] = []
        preferences.onThemeChange = { changes.append($0) }
        #expect(preferences.theme == .system)
        #expect(preferences.theme.appearance == nil)
        for theme in [AppTheme.light, .dark, .system] {
            preferences.theme = theme
            preferences.theme = theme
            let restored = AppPreferences(defaults: defaults)
            #expect(restored.theme == theme)
            #expect(restored.languageOverride == .english)
        }
        #expect(changes == [.light, .dark, .system])
        #expect(defaults.object(forKey: "app.theme") == nil)
        defaults.set("unknown", forKey: "app.theme")
        #expect(AppPreferences(defaults: defaults).theme == .system)
    }

    @Test("Resolve Chinese resources in both SwiftPM directory layouts",
          arguments: ["zh-Hans", "zh-hans"])
    func languageDirectory(_ name: String) throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("Noon-\(UUID().uuidString).bundle")
        let directory = root.appendingPathComponent("\(name).lproj")
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        try Data(#""General" = "通用";"#.utf8).write(to: directory.appendingPathComponent("Localizable.strings"))

        let resources = try #require(Bundle(url: root))
        let chinese = try #require(AppLanguage.simplifiedChinese.translationBundle(in: resources))
        #expect(chinese.localizedString(forKey: "General", value: nil, table: nil) == "通用")
    }

    @Test("The Chinese language option and system hint use the current app language")
    func languageNames() {
        #expect(AppLanguage.simplifiedChinese.displayName(in: .english) == "Simplified Chinese")
        #expect(AppLanguage.simplifiedChinese.displayName(in: .simplifiedChinese) == "简体中文")
        for language in AppLanguage.allCases {
            #expect(AppLanguage.english.displayName(in: language) == "English")
        }
    }

    @Test("Use the first supported language, even when the system includes a region or script")
    func systemMatching() {
        #expect(AppLanguage.matching(["en-GB", "zh-Hans"]) == .english)
        #expect(AppLanguage.matching(["de-DE", "zh-Hans-CN", "en-US"]) == .simplifiedChinese)
        #expect(AppLanguage.matching(["zh_CN"]) == .simplifiedChinese)
        #expect(AppLanguage.matching(["zh-Hant-TW"]) == .simplifiedChinese)
        #expect(AppLanguage.matching(["fr-FR"]) == .english)
        #expect(AppLanguage.matching([]) == .english)
    }

    @Test("Override survives relaunch, follows system again when cleared and leaves other domains alone")
    func persistence() {
        let first = ToolFixture()
        let second = ToolFixture()
        defer {
            first.cleanup()
            second.cleanup()
        }
        let original = first.defaults.array(forKey: "AppleLanguages") as? [String]
        let preferences = AppPreferences(defaults: first.defaults, preferredLanguages: ["zh-CN"])
        var changes: [AppLanguage] = []
        preferences.onLanguageChange = { changes.append($0) }
        #expect(preferences.languageOverride == nil)
        #expect(preferences.language == .simplifiedChinese)

        preferences.languageOverride = .english
        preferences.languageOverride = .english
        preferences.refreshSystemLanguage(["en-US"])
        preferences.refreshSystemLanguage(["zh-Hans"])
        #expect(changes == [.english])
        #expect(AppPreferences(defaults: first.defaults, preferredLanguages: ["zh-CN"]).language == .english)
        #expect(AppPreferences(defaults: second.defaults, preferredLanguages: ["zh-CN"]).language == .simplifiedChinese)

        preferences.languageOverride = nil
        #expect(preferences.language == .simplifiedChinese)
        preferences.refreshSystemLanguage(["en-US"])
        #expect(changes == [.english, .simplifiedChinese, .english])
        #expect(AppPreferences(defaults: first.defaults).languageOverride == nil)
        #expect(first.defaults.array(forKey: "AppleLanguages") as? [String] == original)
    }

    @Test("Choosing the current system language still pins the preference")
    func sameLanguage() {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        let preferences = AppPreferences(defaults: fixture.defaults, preferredLanguages: ["zh-Hans"])
        preferences.languageOverride = .simplifiedChinese
        preferences.refreshSystemLanguage(["en-US"])
        #expect(preferences.language == .simplifiedChinese)
        #expect(AppPreferences(defaults: fixture.defaults, preferredLanguages: ["en-US"]).language == .simplifiedChinese)
        preferences.languageOverride = nil
        #expect(preferences.language == .english)
    }

    @Test("Tool labels, status and key names use the selected language without restarting a tool")
    func toolLanguage() throws {
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        let tools = fixture.makeRuntime()
        defer { tools.shutdown() }
        let preferences = AppPreferences(defaults: fixture.defaults, preferredLanguages: ["en"])
        let entry = try #require(tools.current)
        let tool = try #require(tools.listeningModes)
        let token = try #require(fixture.keys.actions.keys.first)
        let status = ListeningStatus(.failure(.selectHeadphones))
        let space = KeyChord(keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey))
        #expect(preferences.language(entry.titleKey) == "Listening Modes")
        #expect(preferences.language(status.detailKey) == "Connect noise-cancelling headphones first.")
        #expect(space.label(in: preferences.language) == "⌃Space")

        preferences.languageOverride = .simplifiedChinese
        #expect(preferences.language(entry.titleKey) == "聆听模式")
        #expect(preferences.language(entry.summaryKey) == "一键切换降噪与通透")
        let shortcut = try #require(entry.shortcutTitleKey)
        #expect(preferences.language(shortcut) == "切换降噪与通透")
        #expect(preferences.language(status.detailKey) == "请先连接支持降噪的耳机")
        #expect(preferences.language(ListeningMode.noiseCancellation.titleKey) == "降噪")
        #expect(preferences.language(ListeningMode.transparency.titleKey) == "通透")
        #expect(space.label(in: preferences.language) == "⌃空格")
        #expect(preferences.language("New untranslated text") == "New untranslated text")
        #expect(tools.listeningModes === tool)
        #expect(fixture.keys.actions.keys.first == token)
        #expect(fixture.headphones.writes.withLock { $0.isEmpty })
    }

    @Test("All listening errors and new settings labels have a Chinese translation")
    func translationCoverage() {
        let errors: [ListeningError] = [
            .selectHeadphones, .selectOutput, .unsupported, .readOnly, .unreadable,
            .outputChanged, .writeFailed, .unconfirmed, .cancelled
        ]
        let keys = ["General", "App Language", "Follow System", "Changes apply immediately to Noon only.",
                    "Appearance", "Light", "Dark", "Launch at Login", "Open Login Items…",
                    "Allow Noon in Login Items.", "Launch at login is unavailable.",
                    "Couldn’t update the login item. Try again.",
                    "Run in the menu bar without a window.",
                    "Settings", "Noon Settings", "About Noon", "Hide Noon", "Hide Others", "Show All", "Quit Noon",
                    "Edit", "Undo", "Redo", "Cut", "Copy", "Paste", "Select All",
                    "Window", "Minimize", "Zoom", "Close",
                    "System Monitor", "CPU and GPU load, temperatures, memory and uptime.",
                    "Usage · Last 60s", "Sampling…", "%ds ago", "Current usage", "Temperature unavailable",
                    "Hottest available sensor", "Memory", "RAM", "Used memory as a share of physical memory.",
                    "Used / physical memory", "Memory pressure", "Normal", "Elevated", "Critical",
                    "System Uptime", "%dd %dh", "%dh %dm", "%d min", "< 1 min",
                    "Keep Awake", "Prevent idle sleep", "Keep Awake Shortcut", "Toggle Keep Awake",
                    "Couldn’t apply Keep Awake. Try again.", "Keep display on while awake", "Until…",
                    "Keep Awake is off", "Keep Awake timer ended", "Stop Keeping Awake", "Running",
                    "Prevent idle sleep while you work.", "Default duration", "Default · %@",
                    "Used by the switch and shortcut.", "Keeping awake", "Until %@", "Until %@ tomorrow",
                    "Keep awake when Noon starts",
                    "Start once for the default duration when Noon opens.",
                    "All",
                    "Back",
                    "Search tools",
                    "Clear search",
                    "No matching tools",
                    "Other tools",
                    "Pin to the toolbar",
                    "Unpin from the toolbar",
                    "Keep at least one favorite.",
                    "Unpin a tool to add another.",
                    "Pin up to %d tools. Find the rest under All.",
                    "End time", "Today", "Tomorrow", "Start", "Apply"] + errors.map(\.messageKey)
                    + AwakeDuration.allCases.map(\.titleKey)
        for key in keys {
            #expect(AppLanguage.english(key) == key)
            #expect(AppLanguage.simplifiedChinese(key) != key)
            #expect(!AppLanguage.simplifiedChinese(key).isEmpty)
        }
    }
}
