// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import IOKit.pwr_mgt

/// A scoped power assertion. No change to the user's sleep or lock preferences.
public final class IdleSleepAssertion {
    private let system: IOPMAssertionID
    private let display: IOPMAssertionID?

    /// A timeout of zero means until released. powerd also enforces timed sessions
    /// if the application cannot run its expiry callback on time.
    public init(keepDisplayOn: Bool, timeout: TimeInterval) throws {
        let system = try Self.acquire("PreventUserIdleSystemSleep", timeout: timeout)
        do {
            display = keepDisplayOn ? try Self.acquire("PreventUserIdleDisplaySleep", timeout: timeout) : nil
        } catch {
            IOPMAssertionRelease(system)
            throw error
        }
        self.system = system
    }

    deinit {
        if let display { IOPMAssertionRelease(display) }
        IOPMAssertionRelease(system)
    }

    private static func acquire(_ type: String, timeout: TimeInterval) throws -> IOPMAssertionID {
        var id: IOPMAssertionID = 0
        let status = IOPMAssertionCreateWithDescription(
            type as CFString, "Noon Keep Awake" as CFString, nil, nil, nil, timeout, nil, &id
        )
        guard status == kIOReturnSuccess else {
            throw NSError(domain: NSMachErrorDomain, code: Int(status))
        }
        return id
    }
}
