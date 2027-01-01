// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Carbon.HIToolbox
import Foundation
import SwiftUI

@MainActor
final class WorkbenchPanelController: NSObject, NSWindowDelegate {
    static let panelWidth: CGFloat = 356
    private var panelHeight: CGFloat = 112
    private var pendingHeight: CGFloat?

    private let panel: WorkbenchPanel
    private let hostingContainer: HostingContainer<WorkbenchView>
    private let activationHandoff: ActivationHandoff
    let session: PanelSession

    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private weak var lastAnchorButton: NSStatusBarButton?
    private var automaticDismissalTime: TimeInterval?
    private(set) var openedOverFullScreen = false

    var onVisibilityChanged: ((Bool) -> Void)?

    var isVisible: Bool {
        panel.isVisible
    }

    var visibleFrame: NSRect? { panel.isVisible ? panel.frame : nil }

    init(tools: ToolRuntime, preferences: AppPreferences, activationHandoff: ActivationHandoff) {
        self.session = PanelSession(tools: tools)
        self.activationHandoff = activationHandoff
        self.panel = WorkbenchPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: panelHeight)
        )
        self.hostingContainer = HostingContainer(rootView: WorkbenchView(session: session), preferences: preferences)
        super.init()

        session.onResize = { [weak self] height in self?.requestResize(to: height) }
        panel.delegate = self
        panel.contentView = hostingContainer
    }

    func toggle(anchoredTo button: NSStatusBarButton?) {
        if isVisible {
            dismiss(restorePreviousApp: true)
            return
        }

        // Focus loss or the global monitor may already have closed the panel for
        // this press. A forwarded status action can originate in another window.
        if let automaticDismissalTime, let press = NSApp.currentEvent,
           press.type == .leftMouseDown, press.timestamp <= automaticDismissalTime { return }
        show(anchoredTo: button)
    }

    func show(anchoredTo button: NSStatusBarButton?) {
        automaticDismissalTime = nil
        if let button {
            lastAnchorButton = button
        }
        let wasVisible = panel.isVisible
        if !wasVisible {
            // Capture this before the panel can become the active application's key window.
            openedOverFullScreen = FullScreenSpace.isActive(on: button?.window?.screen ?? NSScreen.main)
            activationHandoff.captureFrontmostApplication()
            NotificationCenter.default.addObserver(
                self, selector: #selector(anchorMoved(_:)), name: NSWindow.didMoveNotification, object: nil
            )
        }

        session.tools.setPanelVisible(true)
        positionPanel(anchoredTo: button ?? lastAnchorButton)
        installEventMonitors()

        panel.makeKeyAndOrderFront(nil)
        if !openedOverFullScreen, !NSApp.isActive {
            // A direct status item click should take focus from another utility's panel.
            // Passive launches still use cooperative activation.
            if let button, let window = button.window, let event = NSApp.currentEvent,
               event.window === window, event.type == .leftMouseDown {
                NSApp.activate(ignoringOtherApps: true)
            } else {
                NSApp.activate()
            }
        }
        panel.recalculateKeyViewLoop()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isVisible else { return }
            self.positionPanel(anchoredTo: self.lastAnchorButton)
        }
        onVisibilityChanged?(true)
    }

    func dismiss(restorePreviousApp: Bool) {
        guard panel.isVisible else {
            if restorePreviousApp {
                activationHandoff.restorePreviousApplication()
            }
            return
        }

        if !restorePreviousApp {
            automaticDismissalTime = ProcessInfo.processInfo.systemUptime
        }
        removeEventMonitors()
        openedOverFullScreen = false
        NotificationCenter.default.removeObserver(self, name: NSWindow.didMoveNotification, object: nil)
        session.closeDirectory(resume: false)
        session.tools.setPanelVisible(false)

        panel.orderOut(nil)
        onVisibilityChanged?(false)

        if restorePreviousApp {
            activationHandoff.restorePreviousApplication()
        } else {
            activationHandoff.clear()
        }
    }

    @objc private func anchorMoved(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === lastAnchorButton?.window, panel.isVisible else {
            return
        }
        positionPanel(anchoredTo: lastAnchorButton)
    }

    private func requestResize(to height: CGFloat) {
        guard height.isFinite, height > 0 else { return }
        let scheduled = pendingHeight != nil
        pendingHeight = height
        guard !scheduled else { return }

        // Wait for SwiftUI to finish laying out the old frame before resizing the AppKit window.
        DispatchQueue.main.async { [weak self] in
            guard let self, let height = self.pendingHeight else { return }
            self.pendingHeight = nil
            guard self.panelHeight != height else { return }
            self.panelHeight = height
            if self.isVisible {
                self.positionPanel(anchoredTo: self.lastAnchorButton)
                self.panel.recalculateKeyViewLoop()
            }
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        let primaryPress = NSEvent.pressedMouseButtons & 1 != 0 &&
            NSEvent.modifierFlags.isDisjoint(with: [.control, .command])
        handleOutsideInteraction(at: primaryPress ? NSEvent.mouseLocation : nil)
    }

    func handleOutsideInteraction(at point: NSPoint?) {
        guard panel.isVisible else { return }
        // Let the status button toggle the panel even if it receives a new
        // timestamp when the system forwards this press.
        if let point, lastAnchorButton?.window?.frame.contains(point) == true { return }
        dismiss(restorePreviousApp: false)
    }

    private func positionPanel(anchoredTo button: NSStatusBarButton?) {
        let panelSize = NSSize(width: Self.panelWidth, height: panelHeight)

        var anchor: NSRect?
        var display: NSScreen?
        if let button, let window = button.window, window.isVisible, !window.frame.isEmpty {
            let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
            anchor = rect
            display = NSScreen.screens.first { $0.frame.contains(NSPoint(x: rect.midX, y: rect.midY)) }
        }
        let screen = display ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let bounds = Self.placement(size: panelSize, anchor: display == nil ? nil : anchor, visible: visible)
        panel.setFrame(bounds, display: true)
    }

    static func placement(size: NSSize, anchor: NSRect?, visible: NSRect) -> NSRect {
        // AppKit can expose a transient status item at the origin before menu bar layout.
        // Only use a converted button frame near the top edge of its own display.
        guard let anchor, !anchor.isEmpty, anchor.maxY >= visible.maxY - 4,
              anchor.minY >= visible.maxY - 64 else {
            return NSRect(x: visible.maxX - size.width - 16, y: visible.maxY - size.height - 12,
                          width: size.width, height: size.height)
        }
        let minX = visible.minX + 8
        let maxX = max(minX, visible.maxX - size.width - 8)
        let x = min(max((anchor.midX - size.width * 0.5).rounded(), minX), maxX)
        let top = min(visible.maxY, anchor.minY) - 6
        return NSRect(x: x, y: max(visible.minY + 8, top - size.height), width: size.width, height: size.height)
    }

    private func installEventMonitors() {
        if globalMouseMonitor == nil {
            let openedAt = ProcessInfo.processInfo.systemUptime
            globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                // A copy of the status item click may arrive after the panel opens.
                guard event.timestamp > openedAt else { return }
                self?.handleGlobalMouseDown(event)
            }
        }

        if localKeyMonitor == nil {
            localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                return self.handleLocalKeyDown(event)
            }
        }
    }

    private func removeEventMonitors() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }

    private func handleGlobalMouseDown(_ event: NSEvent) {
        guard panel.isVisible else { return }
        let anchor = lastAnchorButton?.window
        guard event.windowNumber != panel.windowNumber, event.windowNumber != anchor?.windowNumber else { return }

        // Global event coordinates use the top left of the primary display.
        // Use the click's position even if the pointer has already moved.
        let point: NSPoint
        if let location = event.cgEvent?.location, let primary = NSScreen.screens.first {
            point = NSPoint(x: location.x, y: primary.frame.maxY - location.y)
        } else {
            point = NSEvent.mouseLocation
        }
        guard !panel.frame.contains(point) else { return }
        handleOutsideInteraction(at: point)
    }

    private func handleLocalKeyDown(_ event: NSEvent) -> NSEvent? {
        guard panel.isVisible,
              event.window === panel || (event.window == nil && panel.isKeyWindow) else { return event }
        if let client = panel.firstResponder as? NSTextInputClient, client.hasMarkedText() { return event }
        let significantModifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.keyCode == kVK_ANSI_K, significantModifiers == .command, session.tools.enabled.count > 1 {
            if !event.isARepeat {
                if session.directory == nil { session.openDirectory() } else { session.closeDirectory() }
            }
            return nil
        }
        if let directory = session.directory, significantModifiers.isEmpty {
            switch Int(event.keyCode) {
            case kVK_Escape: session.escapeDirectory()
            case kVK_UpArrow: directory.move(by: -1)
            case kVK_DownArrow: directory.move(by: 1)
            case kVK_Return, kVK_ANSI_KeypadEnter:
                if let id = directory.highlighted { session.select(id) }
            default: return event
            }
            return nil
        }

        if event.keyCode == kVK_Tab, significantModifiers == .control || significantModifiers == [.control, .shift] {
            let entries = session.tools.enabled
            guard entries.count > 1, let index = entries.firstIndex(where: { $0.id == session.current?.id })
            else { return event }
            let step = significantModifiers.contains(.shift) ? -1 : 1
            session.select(entries[(index + step + entries.count) % entries.count].id)
            return nil
        }
        if event.keyCode == kVK_Escape && significantModifiers.isEmpty {
            dismiss(restorePreviousApp: true)
            return nil
        }

        return event
    }
}
