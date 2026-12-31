// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing
@testable import NoonApp

@MainActor
struct ToolPickerTests {
    @Test("All tools searches both languages, highlights running tools and returns to the chosen tool")
    func directory() throws {
        let f = ToolFixture()
        let tools = ToolRuntime(defaults: f.defaults, catalog: [
            .listeningModes(f.makeTool),
            .keepAwake { KeepAwakeTool(defaults: f.defaults, registry: f.keys) { _, _ in NSObject() } }
        ])
        defer { tools.shutdown(); f.cleanup() }
        let panel = PanelSession(tools: tools)
        tools.setPanelVisible(true)
        let awake = try #require(tools.keepAwake)
        awake.choose(.thirty)
        let active = try #require(awake.session)
        panel.openDirectory()
        let list = try #require(panel.directory)
        #expect(list.entries.map(\.id) == [.keepAwake, .listeningModes])
        list.move(by: -1)
        #expect(list.highlighted == .listeningModes)
        list.query = "  唤醒 "
        #expect(list.highlighted == .keepAwake)
        list.query = "Listening"
        #expect(list.highlighted == .listeningModes)
        list.query = "no such tool"
        #expect(list.highlighted == nil)
        panel.escapeDirectory()
        #expect(list.query.isEmpty)
        panel.escapeDirectory()
        #expect(panel.directory == nil && panel.current?.id == .listeningModes)
        panel.openDirectory()
        panel.select(.keepAwake)
        #expect(panel.directory == nil && awake.panelVisible)
        #expect(awake.session == active)
        panel.openDirectory()
        tools.setEnabled(false, for: .keepAwake)
        #expect(panel.directory?.entries.map(\.id) == [.listeningModes])
        panel.closeDirectory()
    }

    @Test("Favorites keep their order, exclude disabled tools and survive relaunch")
    func favorites() {
        let f = ToolFixture()
        defer { f.cleanup() }
        let catalog = (0..<8).map { n in
            ToolRegistration(id: ToolID(rawValue: "sample\(n)"), titleKey: "Sample \(n)",
                             symbol: "circle", summaryKey: "", make: f.makeTool)
        }
        let ids = catalog.map(\.id)
        let tools = ToolRuntime(defaults: f.defaults, catalog: catalog)
        #expect(tools.favorites.map(\.id) == Array(ids.prefix(5)))
        tools.toggleFavorite(ids[7])
        #expect(!tools.favorites.contains { $0.id == ids[7] })
        tools.toggleFavorite(ids[1])
        tools.toggleFavorite(ids[7])
        tools.select(ids[6])
        #expect(tools.current?.id == ids[6])
        let saved = [ids[0], ids[2], ids[3], ids[4], ids[7]]
        #expect(tools.favorites.map(\.id) == saved)
        tools.shutdown()
        let reopened = ToolRuntime(defaults: f.defaults, catalog: catalog)
        defer { reopened.shutdown() }
        #expect(reopened.favorites.map(\.id) == saved)
        reopened.setEnabled(false, for: ids[2])
        #expect(!reopened.favorites.contains { $0.id == ids[2] })
        reopened.setEnabled(true, for: ids[2])
        #expect(reopened.favorites.map(\.id) == saved)
        for id in saved { reopened.toggleFavorite(id) }
        #expect(reopened.favorites.map(\.id) == [ids[7]])
        reopened.setEnabled(false, for: ids[7])
        #expect(reopened.favorites.first?.id == ids[0])
        for id in ids.prefix(5) { reopened.setEnabled(false, for: id) }
        #expect(reopened.favorites.map(\.id) == [ids[5], ids[6]])
    }
}
