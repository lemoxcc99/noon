// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import NoonCore
import Observation

extension ToolID {
    static let keepAwake = ToolID(rawValue: "keepAwake")
}

enum AwakeDuration: Int, CaseIterable {
    case fifteen = 15, thirty = 30, hour = 60, twoHours = 120, fourHours = 240, eightHours = 480, indefinite = 0

    var titleKey: String {
        switch self {
        case .fifteen: "15 min"
        case .thirty: "30 min"
        case .hour: "1 hr"
        case .twoHours: "2 hr"
        case .fourHours: "4 hr"
        case .eightHours: "8 hr"
        case .indefinite: "Until stopped"
        }
    }
}

struct AwakeSession: Equatable {
    let duration: AwakeDuration? // nil for a specific end time
    let end: Date? // nil for an indefinite session

    private let startedAt = Date()

    func remainingFraction(at date: Date) -> Double {
        guard let end else { return 1 }
        let length = end.timeIntervalSince(startedAt)
        guard length > 0 else { return 0 }
        return min(1, max(0, end.timeIntervalSince(date) / length))
    }

    func countdown(at date: Date) -> String? {
        guard let end else { return nil }
        // A SwiftUI timeline can deliver a sample from just before a preset change.
        var seconds = max(0, Int(ceil(end.timeIntervalSince(date))))
        if let duration { seconds = min(seconds, duration.rawValue * 60) }
        let clock = String(format: "%02d:%02d", seconds / 60 % 60, seconds % 60)
        return seconds >= 3600 ? "\(seconds / 3600):" + clock : clock
    }

    static func nextEnd(at time: Date, after now: Date = Date(), calendar: Calendar = .current) -> Date {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.nextDate(after: now, matching: parts, matchingPolicy: .nextTime)
            ?? now.addingTimeInterval(60)
    }
}

@MainActor
@Observable
final class KeepAwakeTool {
    enum Feedback {
        case started(AwakeDuration), stopped, expired, failed
    }

    private static let durationKey = ToolID.keepAwake.preferencePrefix + ".duration"
    private static let launchKey = ToolID.keepAwake.preferencePrefix + ".startOnLaunch"
    private static let displayKey = ToolID.keepAwake.preferencePrefix + ".display"
    @ObservationIgnored var onFeedback: ((Feedback) -> Void)?
    let shortcuts: ShortcutBindings
    private let defaults: UserDefaults
    private let acquire: (Bool, TimeInterval) throws -> AnyObject
    @ObservationIgnored private var assertion: AnyObject?
    @ObservationIgnored private var expiry: Task<Void, Never>?
    @ObservationIgnored private var enabled = false
    private(set) var session: AwakeSession?
    private(set) var failed = false
    private(set) var panelVisible = false
    private(set) var keepDisplayOn: Bool
    var startOnLaunch: Bool {
        didSet { defaults.set(startOnLaunch, forKey: Self.launchKey) }
    }
    var defaultDuration: AwakeDuration {
        didSet { defaults.set(defaultDuration.rawValue, forKey: Self.durationKey) }
    }
    var isEngaged: Bool { session != nil }

    init(defaults: UserDefaults, registry: any HotKeyRegistering,
         acquire: @escaping (Bool, TimeInterval) throws -> AnyObject = {
             try IdleSleepAssertion(keepDisplayOn: $0, timeout: $1)
         }) {
        self.defaults = defaults
        self.acquire = acquire
        startOnLaunch = defaults.bool(forKey: Self.launchKey)
        keepDisplayOn = defaults.bool(forKey: Self.displayKey)
        defaultDuration = (defaults.object(forKey: Self.durationKey) as? Int)
            .flatMap(AwakeDuration.init(rawValue:)) ?? .hour
        shortcuts = ShortcutBindings(defaults: defaults, registry: registry,
                                     toolID: .keepAwake, defaultKey: .defaultKeepAwake)
    }

    func start() {
        enabled = true
        shortcuts.start { [weak self] in self?.toggle(report: true) }
    }

    func applicationDidLaunch() {
        guard enabled, startOnLaunch, !isEngaged else { return }
        choose(defaultDuration)
        if failed { onFeedback?(.failed) }
    }

    func setPanelVisible(_ visible: Bool) {
        panelVisible = visible
        if let end = session?.end, end <= Date() { finish() }
    }

    func stop() {
        enabled = false
        panelVisible = false
        shortcuts.stop()
        finish()
    }

    func toggle(report: Bool = false) {
        guard enabled else { return }
        if isEngaged { finish() } else { choose(defaultDuration) }
        guard report else { return }
        if failed { onFeedback?(.failed) }
        else if isEngaged { onFeedback?(.started(defaultDuration)) }
        else { onFeedback?(.stopped) }
    }

    func setKeepDisplayOn(_ value: Bool) {
        guard enabled, value != keepDisplayOn else { return }
        if let session {
            activate(session, display: value)
            if failed { return }
        }
        keepDisplayOn = value
        defaults.set(value, forKey: Self.displayKey)
    }

    func activate(until end: Date) {
        activate(AwakeSession(duration: nil, end: end), display: keepDisplayOn)
    }

    func choose(_ duration: AwakeDuration) {
        if session?.duration == duration {
            finish()
            return
        }
        let end = duration == .indefinite ? nil : Date().addingTimeInterval(Double(duration.rawValue * 60))
        activate(AwakeSession(duration: duration, end: end), display: keepDisplayOn)
    }

    private func activate(_ next: AwakeSession, display: Bool) {
        guard enabled else { return }
        let seconds = next.end?.timeIntervalSinceNow ?? 0
        guard next.end == nil || seconds > 0 else { return }
        do {
            // Acquire before replacing the current assertion, including when changing presets.
            assertion = try acquire(display, seconds)
        } catch {
            failed = true
            return
        }
        failed = false
        session = next
        expiry?.cancel()
        expiry = nil
        if next.end != nil {
            expiry = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
                guard !Task.isCancelled else { return }
                self?.finish()
                self?.onFeedback?(.expired)
            }
        }
    }

    private func finish() {
        expiry?.cancel()
        expiry = nil
        assertion = nil
        session = nil
        failed = false
    }
}
