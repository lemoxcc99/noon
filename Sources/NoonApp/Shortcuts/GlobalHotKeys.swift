// SPDX-License-Identifier: GPL-3.0-or-later

import Carbon.HIToolbox
import Foundation

@MainActor
protocol HotKeyRegistering: AnyObject {
    func register(_ chord: KeyChord, action: @escaping @MainActor () -> Void) -> UInt32?
    func unregister(_ token: UInt32)
}

@MainActor
final class GlobalHotKeys: HotKeyRegistering {
    static let shared = GlobalHotKeys()
    static let signature: OSType = 0x4E6F_6F6E

    private struct Registration {
        let reference: EventHotKeyRef
        let action: @MainActor () -> Void
    }

    private var handler: EventHandlerRef?
    private var registrations: [UInt32: Registration] = [:]
    private var held: Set<UInt32> = []
    private var serial: UInt32 = 0

    private init() {}

    func register(_ chord: KeyChord, action: @escaping @MainActor () -> Void) -> UInt32? {
        guard chord.isValid, !systemUses(chord), installHandler() else { return nil }
        serial &+= 1
        let identifier = EventHotKeyID(signature: Self.signature, id: serial)
        var reference: EventHotKeyRef?
        let result = RegisterEventHotKey(
            chord.keyCode, chord.modifiers, identifier, GetApplicationEventTarget(),
            OptionBits(kEventHotKeyExclusive), &reference
        )
        guard result == noErr, let reference else {
            removeHandlerIfUnused()
            return nil
        }
        registrations[serial] = Registration(reference: reference, action: action)
        return serial
    }

    func unregister(_ token: UInt32) {
        guard let entry = registrations.removeValue(forKey: token) else { return }
        UnregisterEventHotKey(entry.reference)
        held.remove(token)
        removeHandlerIfUnused()
    }

    private func systemUses(_ chord: KeyChord) -> Bool {
        var values: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&values) == noErr,
              let keys = values?.takeRetainedValue() as? [[String: Any]] else { return false }
        return keys.contains { key in
            guard key["kHISymbolicHotKeyEnabled"] as? Bool == true,
                  let code = key["kHISymbolicHotKeyCode"] as? NSNumber,
                  let flags = key["kHISymbolicHotKeyModifiers"] as? NSNumber else { return false }
            return code.uint32Value == chord.keyCode && flags.uint32Value & KeyChord.modifierMask == chord.modifiers
        }
    }

    private func installHandler() -> Bool {
        guard handler == nil else { return true }
        var events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            let result = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier
            )
            guard result == noErr else { return OSStatus(eventNotHandledErr) }
            let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            return MainActor.assumeIsolated {
                guard identifier.signature == GlobalHotKeys.signature else { return OSStatus(eventNotHandledErr) }
                return GlobalHotKeys.shared.deliver(token: identifier.id, pressed: pressed)
            }
        }, events.count, &events, nil, &handler)
        return status == noErr
    }

    private func deliver(token: UInt32, pressed: Bool) -> OSStatus {
        guard let registration = registrations[token] else { return OSStatus(eventNotHandledErr) }
        if pressed {
            if held.insert(token).inserted { registration.action() }
        } else {
            held.remove(token)
        }
        return noErr
    }

    private func removeHandlerIfUnused() {
        guard registrations.isEmpty, let handler else { return }
        RemoveEventHandler(handler)
        self.handler = nil
    }
}
