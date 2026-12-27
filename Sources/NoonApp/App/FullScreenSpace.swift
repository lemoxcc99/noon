// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

/// AppKit's presentation options can be empty when a different app owns the
/// full-screen Space. As in Vorssaint's SpaceWindowBridge, look up the active
/// Space per display. These WindowServer symbols are optional and read-only.
enum FullScreenSpace {
    private typealias Connection = @convention(c) () -> UInt32
    private typealias CopyDisplays = @convention(c) (UInt32) -> Unmanaged<CFArray>?

    @MainActor
    static func isActive(on screen: NSScreen?) -> Bool {
        let fallback = NSApp.currentSystemPresentationOptions.contains(.fullScreen)
        let symbols = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let connection = dlsym(symbols, "CGSMainConnectionID"),
              let copyDisplays = dlsym(symbols, "CGSCopyManagedDisplaySpaces") else { return fallback }
        let id = unsafeBitCast(connection, to: Connection.self)()
        guard id != 0, let displays = unsafeBitCast(copyDisplays, to: CopyDisplays.self)(id)?
            .takeRetainedValue() as? [[String: Any]] else { return fallback }

        let target: String?
        if NSScreen.screensHaveSeparateSpaces && displays.count > 1 {
            guard let number = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else {
                return fallback
            }
            target = CFUUIDCreateString(nil, uuid) as String
        } else {
            target = nil
        }
        return isFullScreen(displays, target: target) ?? fallback
    }

    static func isFullScreen(_ displays: [[String: Any]], target: String?) -> Bool? {
        var result: Bool?
        for display in displays {
            if let target, display["Display Identifier"] as? String != target { continue }
            guard let current = display["Current Space"] as? [String: Any] else { continue }
            let spaces = display["Spaces"] as? [[String: Any]]
            let id = current["id64"] as? NSNumber
            let type = current["type"] as? Int ?? spaces?.first {
                id != nil && $0["id64"] as? NSNumber == id
            }?["type"] as? Int
            if type == 4 { return true }
            if type == 0 { result = false }
        }
        return result
    }
}
