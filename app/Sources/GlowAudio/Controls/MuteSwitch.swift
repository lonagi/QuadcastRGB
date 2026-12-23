// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import Foundation

/// A mute control of the mic. Like `Fader`, it shows our own change at once and the device's word after that.
@MainActor
final class MuteSwitch {
    private static let settleTime: TimeInterval = 0.4

    private let hal: any AudioHAL
    private let scheduler: any Scheduler
    private let device: AudioObjectID
    private let properties: [AudioProperty]
    private let onChange: @MainActor () -> Void

    private var reading = false
    private var requested: Bool?
    private var listeners: [HALListener] = []
    private var settling: ScheduledWork?

    /// nil when the device has no such control or it can not be changed.
    init?(
        hal: any AudioHAL, scheduler: any Scheduler, device: AudioObjectID, scope: AudioObjectPropertyScope,
        onChange: @escaping @MainActor () -> Void
    ) {
        properties = hal.settableElements(kAudioDevicePropertyMute, scope, of: device)
            .map { AudioProperty(selector: kAudioDevicePropertyMute, scope: scope, element: $0) }
        guard !properties.isEmpty else { return nil }
        self.hal = hal
        self.scheduler = scheduler
        self.device = device
        self.onChange = onChange

        let reload = Coalesced(scheduler) { [weak self] in self?.reload() }
        listeners = properties.map { hal.listen(to: $0, of: device) { reload.trigger() } }
        read()
    }

    var isMuted: Bool { requested ?? reading }

    func set(_ muted: Bool) {
        requested = muted
        for property in properties { hal.set(property, of: device, to: UInt32(muted ? 1 : 0)) }
        settling?.cancel()
        settling = scheduler.after(Self.settleTime) { [weak self] in
            self?.settling = nil
            self?.requested = nil
            self?.reload()
        }
        onChange()
    }

    func reload() {
        read()
        onChange()
    }

    func cancel() {
        listeners.forEach { $0.cancel() }
        listeners = []
        settling?.cancel()
        settling = nil
    }

    private func read() {
        let values = properties.compactMap { hal.number($0, of: device) }
        guard values.count == properties.count else { return }
        reading = values.allSatisfy { $0 != 0 }
    }
}
