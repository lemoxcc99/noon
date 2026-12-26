// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

@main
struct NoonAppMain {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let appDelegate = AppDelegate()
        application.delegate = appDelegate
        withExtendedLifetime(appDelegate) { application.run() }
    }
}
