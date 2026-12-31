// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Carbon.HIToolbox

struct KeyChord: Equatable, Codable, Sendable {
    let keyCode: UInt32
    let modifiers: UInt32

    static let defaultToggle = KeyChord(keyCode: UInt32(kVK_ANSI_N), modifiers: UInt32(controlKey | shiftKey))
    static let defaultKeepAwake = KeyChord(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(controlKey | shiftKey))
    static let modifierMask = UInt32(cmdKey | optionKey | controlKey | shiftKey)

    init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    @MainActor
    init(event: NSEvent) {
        var flags: UInt32 = 0
        if event.modifierFlags.contains(.control) { flags |= UInt32(controlKey) }
        if event.modifierFlags.contains(.option) { flags |= UInt32(optionKey) }
        if event.modifierFlags.contains(.shift) { flags |= UInt32(shiftKey) }
        if event.modifierFlags.contains(.command) { flags |= UInt32(cmdKey) }
        self.init(keyCode: UInt32(event.keyCode), modifiers: flags)
    }

    var isValid: Bool {
        guard modifiers & ~Self.modifierMask == 0,
              modifiers & UInt32(cmdKey | controlKey) != 0,
              Self.keys[Int(keyCode)] != nil else { return false }
        if modifiers == cmdKey && keyCode == kVK_ANSI_Comma { return false }
        if modifiers == cmdKey || modifiers == (cmdKey | shiftKey) {
            return !Self.appShortcuts.contains(Int(keyCode))
        }
        return true
    }

    func keyLabels(in localized: AppLanguage) -> [String] {
        var labels = [String]()
        if modifiers & UInt32(controlKey) != 0 { labels.append("⌃") }
        if modifiers & UInt32(optionKey) != 0 { labels.append("⌥") }
        if modifiers & UInt32(shiftKey) != 0 { labels.append("⇧") }
        if modifiers & UInt32(cmdKey) != 0 { labels.append("⌘") }
        labels.append(keyCode == kVK_Space ? localized("Space") : Self.keys[Int(keyCode)] ?? "?")
        return labels
    }

    func label(in language: AppLanguage) -> String { keyLabels(in: language).joined() }

    private static let appShortcuts: Set<Int> = [
        kVK_ANSI_Q, kVK_ANSI_W, kVK_ANSI_O, kVK_ANSI_S, kVK_ANSI_C, kVK_ANSI_V,
        kVK_ANSI_A, kVK_ANSI_H, kVK_ANSI_X, kVK_ANSI_Z
    ]

    private static let keys: [Int: String] = [
        kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D",
        kVK_ANSI_E: "E", kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H",
        kVK_ANSI_I: "I", kVK_ANSI_J: "J", kVK_ANSI_K: "K", kVK_ANSI_L: "L",
        kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O", kVK_ANSI_P: "P",
        kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
        kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X",
        kVK_ANSI_Y: "Y", kVK_ANSI_Z: "Z",
        kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3",
        kVK_ANSI_4: "4", kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7",
        kVK_ANSI_8: "8", kVK_ANSI_9: "9", kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=",
        kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]", kVK_ANSI_Backslash: "\\",
        kVK_ANSI_Semicolon: ";", kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",",
        kVK_ANSI_Period: ".", kVK_ANSI_Slash: "/", kVK_ANSI_Grave: "`",
        kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_LeftArrow: "←", kVK_RightArrow: "→",
        kVK_Space: "Space", kVK_Return: "↩",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5",
        kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
        kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15",
        kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20"
    ]
}
