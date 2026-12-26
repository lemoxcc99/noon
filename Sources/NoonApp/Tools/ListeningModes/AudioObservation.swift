// SPDX-License-Identifier: GPL-3.0-or-later

import CoreAudio
import Foundation
import NoonCore

@MainActor
final class AudioObservation {
    private struct Subscription {
        let object: AudioObjectID
        let selector: AudioObjectPropertySelector
        let block: AudioObjectPropertyListenerBlock
    }

    private var subscriptions: [Subscription] = []
    private var changed: (() -> Void)?

    func start(changed: @escaping () -> Void) {
        stop()
        self.changed = changed
        let system = AudioObjectID(kAudioObjectSystemObject)
        watch(system, kAudioHardwarePropertyDefaultOutputDevice)
        watch(system, kAudioHardwarePropertyDevices)
        reconcile()
    }

    func stop() {
        changed = nil
        remove { _ in true }
    }

    private func reconcile() {
        guard changed != nil else { return }
        let audio = CoreAudioHeadphones()
        let device = try? audio.outputID()
        let bluetooth = Set(audio.bluetoothOutputIDs())
        remove { item in
            if item.object == kAudioObjectSystemObject || item.object == device { return false }
            let availability = item.selector == kAudioDevicePropertyDeviceIsAlive ||
                item.selector == CoreAudioHeadphones.supportSelector
            return !availability || !bluetooth.contains(item.object)
        }
        // An endpoint can go offline while remaining in the system's device list.
        for other in bluetooth where other != device {
            watch(other, kAudioDevicePropertyDeviceIsAlive)
            watch(other, CoreAudioHeadphones.supportSelector)
        }
        guard let device else { return }
        watch(device, kAudioDevicePropertyDeviceIsAlive)
        watch(device, kAudioObjectPropertyName)
        watch(device, CoreAudioHeadphones.modeSelector)
        watch(device, CoreAudioHeadphones.supportSelector)
    }

    private func watch(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) {
        guard !subscriptions.contains(where: { $0.object == object && $0.selector == selector }) else { return }
        var address = AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(object, &address) else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                if selector != CoreAudioHeadphones.modeSelector && selector != kAudioObjectPropertyName {
                    self?.reconcile()
                }
                self?.changed?()
            }
        }
        guard AudioObjectAddPropertyListenerBlock(object, &address, .main, block) == noErr else { return }
        subscriptions.append(Subscription(object: object, selector: selector, block: block))
    }

    private func remove(where shouldRemove: (Subscription) -> Bool) {
        subscriptions.removeAll { item in
            guard shouldRemove(item) else { return false }
            var address = AudioObjectPropertyAddress(
                mSelector: item.selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(item.object, &address, .main, item.block)
            return true
        }
    }
}
