// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import NoonCore

extension ListeningDevice {
    func displayName(in localized: AppLanguage) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? localized("Headphones") : trimmed
    }

    func panelName(in language: AppLanguage) -> String {
        let fullName = displayName(in: language)
        let suffixes = [" - Find My", " – Find My", " — Find My", " - 查找"]
        guard let suffix = suffixes.first(where: { fullName.hasSuffix($0) }),
              fullName.count > suffix.count else { return fullName }
        return String(fullName.dropLast(suffix.count))
    }
}

extension ListeningMode {
    var titleKey: String {
        switch self {
        case .noiseCancellation: "Noise Cancellation"
        case .transparency: "Transparency"
        case .off: "Off"
        case .adaptive: "Adaptive"
        }
    }
}

extension ListeningCommand {
    var titleKey: String {
        switch self {
        case .toggle: "Switch between modes"
        case .noiseCancellation: ListeningMode.noiseCancellation.titleKey
        case .transparency: ListeningMode.transparency.titleKey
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
    var messageKey: String {
        switch self {
        case .selectHeadphones: "Connect noise-cancelling headphones first."
        case .selectOutput: "Select your headphones for sound output."
        case .unsupported: "This output doesn’t support mode switching."
        case .readOnly: "macOS only allows reading this mode"
        case .unreadable: "Couldn’t read the listening mode"
        case .outputChanged: "Sound output changed. Try again."
        case .writeFailed: "Couldn’t change the listening mode"
        case .unconfirmed: "macOS didn’t confirm the change"
        case .cancelled: "Cancelled"
        }
    }
}

extension ListeningStatus {
    var detailKey: String {
        issue?.messageKey ?? device?.mode.titleKey ?? "Checking output…"
    }
}
