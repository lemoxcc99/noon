// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing
@testable import NoonApp

struct FullScreenSpaceTests {
    @Test("A full-screen Space must be current on the display that opened Noon")
    func targetDisplay() {
        let displays: [[String: Any]] = [
            ["Display Identifier": "left", "Current Space": ["id64": 1],
             "Spaces": [["id64": 1, "type": 0], ["id64": 2, "type": 4]]],
            ["Display Identifier": "right", "Current Space": ["id64": 3, "type": 4]]
        ]
        #expect(FullScreenSpace.isFullScreen(displays, target: "left") == false)
        #expect(FullScreenSpace.isFullScreen(displays, target: "right") == true)
        #expect(FullScreenSpace.isFullScreen(displays, target: nil) == true)
        #expect(FullScreenSpace.isFullScreen(displays, target: "missing") == nil)
    }

    @Test("Missing or unfamiliar Space metadata falls back to AppKit")
    func unsupportedMetadata() {
        #expect(FullScreenSpace.isFullScreen([], target: nil) == nil)
        #expect(FullScreenSpace.isFullScreen([["Current Space": ["type": 99]]], target: nil) == nil)
        #expect(FullScreenSpace.isFullScreen([["Current Space": [:], "Spaces": [["type": 4]]]], target: nil) == nil)
    }
}
