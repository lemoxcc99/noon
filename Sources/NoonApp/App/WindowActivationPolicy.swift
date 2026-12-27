// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

/// Only standalone windows own the Dock icon and application menu. Minimized
/// windows still need both. Reopening the same window must not count twice.
@MainActor
final class WindowActivationPolicy: NSObject {
    private var windows = Set<ObjectIdentifier>()
    private var promoted = false

    func include(_ window: NSWindow) {
        if windows.insert(ObjectIdentifier(window)).inserted {
            NotificationCenter.default.addObserver(
                self, selector: #selector(windowWillClose(_:)), name: NSWindow.willCloseNotification, object: window
            )
        }
        if NSApp.activationPolicy() == .accessory {
            // An already-active accessory keeps the previous app's menu even
            // after activate(). Reset that activation between dismissing the
            // panel and presenting the first standalone window.
            let wasActive = NSApp.isActive
            if wasActive { NSApp.hide(nil) }
            promoted = NSApp.setActivationPolicy(.regular)
            if wasActive { NSApp.unhide(nil) }
        }
    }

    func exclude(_ window: NSWindow) {
        guard windows.remove(ObjectIdentifier(window)) != nil else { return }
        NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: window)
        if windows.isEmpty, promoted, NSApp.setActivationPolicy(.accessory) {
            promoted = false
        }
    }

    @objc private func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow { exclude(window) }
    }
}
