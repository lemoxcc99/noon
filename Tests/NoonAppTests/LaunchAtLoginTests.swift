// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import ServiceManagement
import Testing
@testable import NoonApp

@MainActor
struct LaunchAtLoginTests {
    @Test("macOS can report notFound for a new app until its first registration")
    func firstRegistration() async {
        let service = TestLoginItem()
        service.status = .notFound
        let login = LaunchAtLogin(service: service)
        login.refresh()
        #expect(login.isAvailable && !login.isEnabled && service.writes.isEmpty)
        await login.setEnabled(true)
        #expect(login.isEnabled && service.writes == [true])
        await login.setEnabled(false)
        #expect(!login.isEnabled && service.writes == [true, false])
    }

    @Test("Opening settings only reads the login item and respects later system changes")
    func refresh() async {
        let service = TestLoginItem()
        let login = LaunchAtLogin(service: service)
        service.status = .enabled
        login.refresh()
        #expect(login.isEnabled)
        await login.setEnabled(true)
        service.status = .notRegistered
        login.refresh()
        #expect(!login.isEnabled)
        #expect(service.writes.isEmpty)
    }

    @Test("Login items are enabled and removed independently of the theme and language")
    func toggle() async {
        let service = TestLoginItem()
        let fixture = ToolFixture()
        defer { fixture.cleanup() }
        let preferences = AppPreferences(defaults: fixture.defaults, loginItem: service)
        preferences.theme = .dark
        preferences.languageOverride = .english
        let login = preferences.launchAtLogin
        await login.setEnabled(true)
        #expect(login.isEnabled && !login.failed)
        #expect(service.status == .enabled)
        preferences.theme = .light
        #expect(login.isEnabled)
        await login.setEnabled(false)
        #expect(!login.isEnabled && !login.failed)
        #expect(service.writes == [true, false])
        #expect(service.status == .notRegistered)
        #expect(preferences.theme == .light && preferences.languageOverride == .english)
    }

    @Test("Approval requires a user action and never reports a successful launch")
    func approval() async {
        let service = TestLoginItem()
        let login = LaunchAtLogin(service: service)
        service.change = { [weak service] _ in service?.status = .requiresApproval }
        await login.setEnabled(true)
        #expect(!login.isEnabled && login.requiresApproval)
        #expect(!service.settingsOpened)
        login.openSettings()
        #expect(service.settingsOpened)
        service.status = .enabled
        login.refresh()
        #expect(login.isEnabled && !login.requiresApproval)
        #expect(service.writes == [true])
    }

    @Test("Failed requests keep the system value, even when a service returns without throwing")
    func failedChange() async {
        let service = TestLoginItem()
        let login = LaunchAtLogin(service: service)
        service.change = { _ in throw CocoaError(.fileWriteNoPermission) }
        await login.setEnabled(true)
        #expect(!login.isEnabled && login.failed)
        service.status = .enabled
        service.change = { _ in }
        await login.setEnabled(false)
        #expect(login.isEnabled && login.failed)
        service.status = nil
        login.refresh()
        #expect(!login.isAvailable && !login.failed)
        await login.setEnabled(true)
        #expect(service.writes == [true, false])
    }

    @Test("A pending login change can't be submitted twice")
    func pending() async {
        let service = TestLoginItem()
        let login = LaunchAtLogin(service: service)
        service.change = { [weak service, weak login] _ in
            guard let login else { return }
            #expect(login.isUpdating)
            await login.setEnabled(true)
            service?.status = .enabled
        }
        await login.setEnabled(true)
        #expect(service.writes == [true])
        #expect(!login.isUpdating && login.isEnabled)
    }
}
