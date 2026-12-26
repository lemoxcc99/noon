// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import NoonCore

private let languageBundle: Bundle = {
    let resources = Bundle.module
    let preferred = Bundle.preferredLocalizations(from: ["en", "zh-Hans"], forPreferences: Locale.preferredLanguages)
    guard let language = preferred.first,
          let url = resources.url(forResource: language, withExtension: "lproj"),
          let bundle = Bundle(url: url) else { return resources }
    return bundle
}()

func localized(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: languageBundle)
}

extension ListeningDevice {
    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? localized("Headphones") : trimmed
    }

    var panelName: String {
        let fullName = displayName
        let suffixes = [" - Find My", " – Find My", " — Find My", " - 查找"]
        guard let suffix = suffixes.first(where: { fullName.hasSuffix($0) }),
              fullName.count > suffix.count else { return fullName }
        return String(fullName.dropLast(suffix.count))
    }
}

extension ListeningMode {
    var title: String {
        switch self {
        case .noiseCancellation: localized("Noise Cancellation")
        case .transparency: localized("Transparency")
        case .off: localized("Off")
        case .adaptive: localized("Adaptive")
        }
    }
}

extension ListeningCommand {
    var title: String {
        switch self {
        case .toggle: localized("Switch between modes")
        case .noiseCancellation: ListeningMode.noiseCancellation.title
        case .transparency: ListeningMode.transparency.title
        }
    }

    var symbol: String {
        switch self {
        case .toggle: "arrow.left.arrow.right"
        case .noiseCancellation: "waveform.slash"
        case .transparency: "ear"
        }
    }

    var mode: ListeningMode? {
        switch self {
        case .toggle: nil
        case .noiseCancellation: .noiseCancellation
        case .transparency: .transparency
        }
    }
}

extension ListeningError {
    var message: String {
        switch self {
        case .selectHeadphones: localized("Connect noise-cancelling headphones first.")
        case .selectOutput: localized("Select your headphones for sound output.")
        case .unsupported: localized("This output doesn’t support mode switching.")
        case .readOnly: localized("macOS only allows reading this mode")
        case .unreadable: localized("Couldn’t read the listening mode")
        case .outputChanged: localized("Sound output changed. Try again.")
        case .writeFailed: localized("Couldn’t change the listening mode")
        case .unconfirmed: localized("macOS didn’t confirm the change")
        case .cancelled: localized("Cancelled")
        }
    }
}

extension ListeningStatus {
    var detail: String {
        issue?.message ?? device?.mode.title ?? localized("Checking output…")
    }
}
