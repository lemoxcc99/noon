// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Carbon.HIToolbox
import Observation

@MainActor
@Observable
final class ShortcutBindings {
    enum Issue: Equatable {
        case invalid
        case conflict
    }

    // Keep the original toggle preference. Legacy per-mode bindings are never read or registered.
    private let key: String
    let defaultKey: KeyChord?
    private(set) var saved: KeyChord?
    private(set) var recording = false
    private(set) var issue: Issue?
    private var token: UInt32?
    @ObservationIgnored private var dispatch: (() -> Void)?
    private let defaults: UserDefaults
    private let registry: any HotKeyRegistering

    var failed: Bool { saved != nil && token == nil && !recording }

    init(defaults: UserDefaults, registry: any HotKeyRegistering,
         toolID: ToolID, defaultKey: KeyChord? = nil) {
        self.defaultKey = defaultKey
        self.key = toolID.preferencePrefix + ".shortcuts.toggle"
        self.defaults = defaults
        self.registry = registry
        // An absent preference uses the default. A stored JSON null means the user cleared it.
        if defaults.object(forKey: key) == nil {
            saved = defaultKey
        } else if let data = defaults.data(forKey: key),
                  let chord = try? JSONDecoder().decode(KeyChord?.self, from: data), chord.isValid {
            saved = chord
        }
    }

    func start(dispatch: @escaping () -> Void) {
        self.dispatch = dispatch
        restore()
    }

    func stop() {
        unregister()
        recording = false
        issue = nil
        dispatch = nil
    }

    func beginRecording() {
        guard dispatch != nil else { return }
        unregister()
        issue = nil
        recording = true
    }

    func cancelRecording() {
        recording = false
        issue = nil
        restore()
    }

    @discardableResult
    func capture(_ event: NSEvent) -> Bool {
        guard recording, event.type == .keyDown else { return false }
        guard !event.isARepeat else { return true }
        switch Int(event.keyCode) {
        case kVK_Escape:
            cancelRecording()
        case kVK_Delete, kVK_ForwardDelete:
            clear()
        default:
            bind(KeyChord(event: event))
        }
        return true
    }

    func bind(_ chord: KeyChord) {
        guard dispatch != nil else { return }
        guard chord.isValid else {
            issue = .invalid
            return
        }
        recording = false
        issue = nil
        if saved == chord, token != nil { return }
        guard let registration = register(chord) else {
            issue = .conflict
            restore()
            return
        }
        unregister()
        token = registration
        save(chord)
    }

    func clear() {
        unregister()
        save(nil)
        recording = false
        issue = nil
    }

    private func save(_ chord: KeyChord?) {
        saved = chord
        if let data = try? JSONEncoder().encode(chord) {
            defaults.set(data, forKey: key)
        }
    }

    private func register(_ chord: KeyChord) -> UInt32? {
        registry.register(chord) { [weak self] in
            guard let self, !self.recording else { return }
            self.dispatch?()
        }
    }

    private func restore() {
        guard dispatch != nil, !recording, token == nil, let saved else { return }
        token = register(saved)
    }

    private func unregister() {
        if let token { registry.unregister(token) }
        token = nil
    }
}
