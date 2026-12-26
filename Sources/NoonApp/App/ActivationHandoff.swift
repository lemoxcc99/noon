// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Foundation

@MainActor
final class ActivationHandoff {
    private var previousApplication: NSRunningApplication?

    func captureFrontmostApplication() {
        guard let frontmost = NSWorkspace.shared.frontmostApplication else { return }
        if frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApplication = frontmost
        }
    }

    func restorePreviousApplication() {
        let targetApplication = previousApplication
        previousApplication = nil

        guard NSApp.isActive else { return }

        if let targetApplication, !targetApplication.isTerminated {
            NSApp.yieldActivation(to: targetApplication)
            let activated = targetApplication.activate(from: .current, options: [])
            if !activated {
                NSApp.deactivate()
            }
        } else {
            NSApp.deactivate()
        }
    }

    func clear() {
        previousApplication = nil
    }
}
