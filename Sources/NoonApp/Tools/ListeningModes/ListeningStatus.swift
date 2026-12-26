// SPDX-License-Identifier: GPL-3.0-or-later

import NoonCore

struct ListeningStatus: Equatable {
    let device: ListeningDevice?
    let issue: ListeningError?

    init(_ output: Result<ListeningDevice, ListeningError>?) {
        switch output {
        case .success(let current):
            device = current
            issue = current.isWritable ? nil : .readOnly
        case .failure(let error):
            device = nil
            issue = error
        case nil:
            device = nil
            issue = nil
        }
    }

    var isChecking: Bool { device == nil && issue == nil }

    func allows(_ command: ListeningCommand) -> Bool {
        guard let device, issue == nil else { return false }
        return (try? command.target(for: device)) != nil
    }
}
