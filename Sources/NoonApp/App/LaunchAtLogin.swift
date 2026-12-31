// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import ServiceManagement

@MainActor
protocol LoginItemService {
    var status: SMAppService.Status? { get }
    func setEnabled(_ enabled: Bool) async throws
    func openSettings()
}

struct SystemLoginItem: LoginItemService {
    var status: SMAppService.Status? {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return nil }
        return SMAppService.mainApp.status
    }

    func setEnabled(_ enabled: Bool) async throws {
        try await Task.detached(priority: .userInitiated) {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try await SMAppService.mainApp.unregister()
            }
        }.value
    }

    func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

@MainActor
@Observable
final class LaunchAtLogin {
    private let service: any LoginItemService
    private var status: SMAppService.Status?
    private(set) var isUpdating = false
    private(set) var failed = false

    var isEnabled: Bool { status == .enabled }
    var requiresApproval: Bool { status == .requiresApproval }
    // A newly installed .app may return .notFound until its first registration.
    // A bare SwiftPM executable has no login item service at all.
    var isAvailable: Bool { status == .notRegistered || status == .notFound || isEnabled }

    init(service: any LoginItemService) {
        self.service = service
    }

    func refresh() {
        guard !isUpdating else { return }
        let current = service.status
        if current != status { failed = false }
        status = current
    }

    func setEnabled(_ enabled: Bool) async {
        guard !isUpdating else { return }
        refresh()
        guard isAvailable, isEnabled != enabled else { return }
        isUpdating = true
        failed = false
        // A concurrent change in System Settings can make even a duplicate
        // request throw. Always reconcile against macOS after the request.
        try? await service.setEnabled(enabled)
        status = service.status
        failed = isAvailable && isEnabled != enabled
        isUpdating = false
    }

    func openSettings() {
        service.openSettings()
    }
}
