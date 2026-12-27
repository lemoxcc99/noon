// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation

@MainActor
final class StatusItemController: NSObject {
    private let statusItem: NSStatusItem
    private let preferences: AppPreferences

    var isPanelVisible: Bool = false {
        didSet {
            statusItem.button?.highlight(isPanelVisible)
        }
    }

    weak var tools: ToolRuntime?
    var onSettings: (() -> Void)?
    var onTogglePanel: ((NSStatusBarButton?) -> Void)?
    var onQuit: (() -> Void)?

    var button: NSStatusBarButton? {
        statusItem.button
    }

    init(preferences: AppPreferences) {
        self.preferences = preferences
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        statusItem.autosaveName = "app.noon.statusitem"
        statusItem.behavior = []

        if let statusButton = statusItem.button {
            statusButton.image = Self.loadMenuBarIcon()
            statusButton.imagePosition = .imageOnly
            statusButton.toolTip = "Noon"
            statusButton.setAccessibilityLabel("Noon")
            statusButton.target = self
            statusButton.action = #selector(activateButton(_:))
            statusButton.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }
    }

    @objc private func activateButton(_ sender: NSStatusBarButton) {
        guard statusItem.menu == nil else { return }
        let event = NSApp.currentEvent
        if event?.type == .rightMouseDown || (event?.type == .leftMouseDown && event?.modifierFlags.contains(.control) == true) {
            presentContextMenu()
        } else {
            onTogglePanel?(sender)
        }
    }

    private func presentContextMenu() {
        let menu = makeMenu()
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    func makeMenu() -> NSMenu {
        let localized = preferences.language
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(ToolMenuItem(isPanelVisible ? localized("Close Noon") : localized("Open Noon")) { [weak self] in
            self?.onTogglePanel?(self?.button)
        })

        if let tools {
            for entry in tools.enabled {
                guard let items = tools.tool(entry.id)?.contextMenuItems(in: localized), !items.isEmpty else { continue }
                menu.addItem(.separator())
                for item in items { menu.addItem(item) }
            }
        }
        menu.addItem(.separator())
        menu.addItem(ToolMenuItem(localized("Settings") + "…", key: ",") { [weak self] in self?.onSettings?() })
        menu.addItem(ToolMenuItem(localized("Quit Noon"), key: "q") { [weak self] in self?.onQuit?() })
        return menu
    }

    static func loadMenuBarIcon() -> NSImage {
        let targetSize = NSSize(width: 18, height: 18)
        let filenames = ["noon-menubar@1x.png", "noon-menubar@2x.png", "noon-menubar@3x.png"]

        if let mainResources = Bundle.main.resourceURL {
            let bundledDir = mainResources.appendingPathComponent("MenuBar", isDirectory: true)
            if let image = loadTemplateIcon(from: bundledDir, filenames: filenames, targetSize: targetSize) {
                return image
            }
        }

        if let moduleDir = Bundle.noonResources.url(forResource: "MenuBar", withExtension: nil),
           let image = loadTemplateIcon(from: moduleDir, filenames: filenames, targetSize: targetSize) {
            return image
        }

        return makeFallbackVectorIcon(size: targetSize)
    }

    private static func loadTemplateIcon(
        from directory: URL,
        filenames: [String],
        targetSize: NSSize
    ) -> NSImage? {
        var representations: [NSImageRep] = []
        for filename in filenames {
            let fileURL = directory.appendingPathComponent(filename, isDirectory: false)
            if let data = try? Data(contentsOf: fileURL),
               let bitmapRep = NSBitmapImageRep(data: data) {
                bitmapRep.size = targetSize
                representations.append(bitmapRep)
            }
        }
        guard !representations.isEmpty else { return nil }
        let iconImage = NSImage(size: targetSize)
        for representation in representations {
            iconImage.addRepresentation(representation)
        }
        iconImage.isTemplate = true
        return iconImage
    }

    private static func makeFallbackVectorIcon(size: NSSize) -> NSImage {
        let image = NSImage(size: size, flipped: false) { bounds in
            let scale = min(bounds.width, bounds.height) / 18.0
            NSColor.labelColor.setStroke()

            let ringPath = NSBezierPath()
            ringPath.lineWidth = 2.2 * scale
            ringPath.lineCapStyle = .butt
            ringPath.appendArc(
                withCenter: NSPoint(x: bounds.midX - 0.3 * scale, y: bounds.midY - 0.3 * scale),
                radius: 5.8 * scale,
                startAngle: 90,
                endAngle: 360,
                clockwise: false
            )
            ringPath.stroke()

            let quadrantPath = NSBezierPath()
            quadrantPath.lineWidth = 2.2 * scale
            quadrantPath.lineCapStyle = .butt
            quadrantPath.appendArc(
                withCenter: NSPoint(x: bounds.midX + 1.2 * scale, y: bounds.midY + 1.2 * scale),
                radius: 5.8 * scale,
                startAngle: 0,
                endAngle: 90,
                clockwise: false
            )
            quadrantPath.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}

@MainActor
final class ToolMenuItem: NSMenuItem {
    private let invoke: () -> Void

    init(_ title: String, key: String = "", action: @escaping () -> Void) {
        invoke = action
        super.init(title: title, action: #selector(selectAction), keyEquivalent: key)
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError() }

    @objc private func selectAction() {
        invoke()
    }
}
