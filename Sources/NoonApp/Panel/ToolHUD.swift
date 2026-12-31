// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import NoonCore
import SwiftUI

@MainActor
final class ToolHUD {
    private var panel: NSPanel?
    private var dismissal: Task<Void, Never>?

    func show(_ result: Result<ListeningDevice, ListeningError>, language: AppLanguage, avoiding panelFrame: NSRect? = nil) {
        let label: String
        let symbol: String
        switch result {
        case .success(let device):
            label = language(device.mode.titleKey)
            symbol = device.mode == .noiseCancellation ? "waveform.slash" : "ear"
        case .failure(let error):
            label = language(error.messageKey)
            symbol = error == .selectHeadphones || error == .selectOutput ? "headphones" : "exclamationmark.circle"
        }

        let duration: Duration
        switch result {
        case .success: duration = .milliseconds(1700)
        case .failure: duration = .seconds(3)
        }
        show(label: label, symbol: symbol, duration: duration, avoiding: panelFrame)
    }

    func show(label: String, symbol: String, duration: Duration = .milliseconds(1700), avoiding panelFrame: NSRect?) {
        hide()
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
            ?? NSScreen.main else { return }
        let view = NSHostingView(rootView:
            Label(label, systemImage: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(NoonPalette.ink)
                .padding(.horizontal, 20)
                .padding(.vertical, 13)
                .background(.regularMaterial, in: Capsule())
                .fixedSize()
        )
        let size = view.fittingSize
        let frame = screen.visibleFrame
        var bounds = NSRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height - 28,
                            width: size.width, height: size.height)
        if let panelFrame, bounds.intersects(panelFrame) {
            bounds.origin.y = panelFrame.minY - size.height - 10
        }
        let window = NSPanel(
            contentRect: bounds,
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.setAccessibilityLabel(label)
        window.contentView = view
        window.orderFrontRegardless()
        panel = window
        dismissal = Task { [weak self] in
            try? await Task.sleep(for: duration)
            if !Task.isCancelled { self?.hide() }
        }
    }

    func hide() {
        dismissal?.cancel()
        dismissal = nil
        panel?.orderOut(nil)
        panel = nil
    }
}
