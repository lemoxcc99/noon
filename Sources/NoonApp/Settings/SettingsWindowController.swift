// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Carbon.HIToolbox
import SwiftUI
import Observation

enum SettingsDestination: Hashable {
    case general
    case catalog
    case shortcuts
    case tool(ToolID)
}

@MainActor
@Observable
final class SettingsSession {
    let tools: ToolRuntime
    let preferences: AppPreferences
    private(set) var selection: SettingsDestination = .general

    init(tools: ToolRuntime, preferences: AppPreferences) {
        self.tools = tools
        self.preferences = preferences
    }

    func select(_ destination: SettingsDestination) {
        cancelRecording()
        selection = destination
    }

    func cancelRecording() {
        for binding in tools.bindings where binding.recording || binding.issue != nil {
            binding.cancelRecording()
        }
    }

    func record(_ binding: ShortcutBindings) {
        let cancel = binding.recording
        cancelRecording()
        if !cancel { binding.beginRecording() }
    }
}

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    let session: SettingsSession
    private let activation: WindowActivationPolicy
    private var keyMonitor: Any?

    init(tools: ToolRuntime, preferences: AppPreferences, activation: WindowActivationPolicy = WindowActivationPolicy()) {
        self.activation = activation
        session = SettingsSession(tools: tools, preferences: preferences)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 754, height: 464),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.title = preferences.language("Noon Settings")
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.contentMinSize = NSSize(width: 648, height: 390)
        window.backgroundColor = .windowBackgroundColor
        window.identifier = NSUserInterfaceItemIdentifier("noon.settings")
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.contentView = HostingContainer(rootView: ToolSettingsView(session: session), preferences: preferences)
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(_ destination: SettingsDestination? = nil, overFullScreen: Bool = false) {
        guard let window else { return }
        if let destination { session.select(destination) }
        // The reused window can be shown without a new SwiftUI appearance or key event.
        session.preferences.launchAtLogin.refresh()
        let stayOnSpace = overFullScreen && !window.styleMask.contains(.fullScreen)
        if stayOnSpace {
            activation.exclude(window)
        } else {
            activation.include(window)
        }
        if window.isMiniaturized { window.deminiaturize(nil) }
        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.handleKey(event) == true ? nil : event
            }
        }
        // Over another app's full-screen window, put Settings on that Space
        // before activation so macOS doesn't travel to an empty desktop.
        if stayOnSpace { window.makeKeyAndOrderFront(nil) }
        // This is an explicit request to open Settings. A cooperative activate()
        // can leave the launching app in front when starting via --open-settings.
        NSApp.activate(ignoringOtherApps: true)
        if !stayOnSpace { window.makeKeyAndOrderFront(nil) }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        session.preferences.launchAtLogin.refresh()
    }

    func windowDidResignKey(_ notification: Notification) {
        session.cancelRecording()
    }

    func windowWillClose(_ notification: Notification) {
        // Reset on close so minimizing or refocusing keeps the current page.
        session.select(.general)
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        guard let window, window.isVisible,
              event.window === window || (event.window == nil && window.isKeyWindow) else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        // Keep application and window commands available while recording.
        let key = Int(event.keyCode)
        if modifiers == .command && [kVK_ANSI_Q, kVK_ANSI_W, kVK_ANSI_Comma, kVK_ANSI_H, kVK_ANSI_M].contains(key) {
            return false
        }
        if modifiers == [.command, .option], key == kVK_ANSI_H { return false }
        if session.tools.bindings.first(where: { $0.recording })?.capture(event) == true { return true }
        guard Int(event.keyCode) == kVK_Escape, modifiers.isEmpty else { return false }
        if let input = window.firstResponder as? NSTextInputClient, input.hasMarkedText() { return false }
        window.performClose(nil)
        return true
    }
}
