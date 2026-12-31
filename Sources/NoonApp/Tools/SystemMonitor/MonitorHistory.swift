// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import NoonCore

struct MonitorHistory {
    static let duration: TimeInterval = 60

    struct Entry {
        let sample: SystemSample
        let startsSegment: Bool
    }

    private(set) var entries: [Entry] = []
    var latest: SystemSample? { entries.last?.sample }

    mutating func append(_ sample: SystemSample, restarting: Bool) {
        let now = sample.uptime
        guard now.isFinite, now >= 0 else { return }
        if let latest, now <= latest.uptime { entries.removeAll() }
        entries.removeAll { now - $0.sample.uptime > Self.duration }
        let gap = latest.map { now - $0.uptime > 1.75 } ?? true
        entries.append(Entry(sample: sample, startsSegment: restarting || gap))
        if entries.count > 61 { entries.removeFirst(entries.count - 61) }
    }

    /// Snap to an actual reading only within half a sampling interval (plus scheduling tolerance).
    func nearest(secondsAgo: TimeInterval) -> SystemSample? {
        guard let latest, (0...Self.duration).contains(secondsAgo) else { return nil }
        let target = latest.uptime - secondsAgo
        let best = entries.min { abs($0.sample.uptime - target) < abs($1.sample.uptime - target) }
        guard let sample = best?.sample, abs(sample.uptime - target) <= 0.6 else { return nil }
        return sample
    }
}
