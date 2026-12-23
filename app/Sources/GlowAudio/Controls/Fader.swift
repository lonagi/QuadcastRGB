// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import Foundation
import GlowCore

/// One volume control of the mic, moved on all its channels together.
///
/// The device answers a write late, rounds it, and reports every channel separately. Shown as is, a slider would
/// jump back under the finger. So after our own write the asked value is shown until the device settles, and it
/// stays shown for as long as the device keeps the (rounded) answer it gave.
@MainActor
final class Fader {
    private static let settleTime: TimeInterval = 0.4
    /// A drag moves the slider up to 120 times a second and each write waits for the USB device.
    private static let writeInterval: TimeInterval = 0.03
    /// Rounding by the device. Bigger than that means somebody else changed the value.
    private static let roundingTolerance = 0.04
    private static let sameReading = 0.005

    private let hal: any AudioHAL
    private let scheduler: any Scheduler
    private let device: AudioObjectID
    private let scope: AudioObjectPropertyScope
    private let elements: [AudioObjectPropertyElement]
    private let onChange: @MainActor () -> Void

    /// 0...1 for each channel.
    private var readings: [Double] = []
    private var decibels: Double?
    private var requested: Double?
    /// What the device made of `requested`.
    private var answer: [Double] = []

    private var listeners: [HALListener] = []
    private var settling: ScheduledWork?
    private var lateWrite: ScheduledWork?
    private var lastWrite = -TimeInterval.infinity

    /// nil when the device has no such control or it can not be changed.
    init?(
        hal: any AudioHAL, scheduler: any Scheduler, device: AudioObjectID, scope: AudioObjectPropertyScope,
        onChange: @escaping @MainActor () -> Void
    ) {
        elements = hal.settableElements(kAudioDevicePropertyVolumeScalar, scope, of: device)
        guard !elements.isEmpty else { return nil }
        self.hal = hal
        self.scheduler = scheduler
        self.device = device
        self.scope = scope
        self.onChange = onChange

        let reload = Coalesced(scheduler) { [weak self] in self?.reload() }
        listeners = elements.map { element in
            hal.listen(to: scalar(element), of: device) { reload.trigger() }
        }
        read()
    }

    var level: LevelControl {
        let measured = readings.isEmpty ? 0 : readings.reduce(0, +) / Double(readings.count)
        return LevelControl(value: requested ?? measured, decibels: decibels)
    }

    /// True while our own change is on its way, when a reading proves nothing.
    var isSettling: Bool { settling != nil }

    func isAt(_ value: Double) -> Bool {
        requested == value || readings.allSatisfy { abs($0 - value) <= 2 * Self.sameReading }
    }

    func move(to value: Double) {
        requested = value
        settling?.cancel()
        settling = scheduler.after(Self.settleTime) { [weak self] in self?.settle() }
        writeWhenAllowed()
        onChange()
    }

    /// Reads the device again and drops the asked value if somebody else changed it.
    func reload() {
        read()
        if !isSettling, requested != nil, !readings.isClose(to: answer, within: Self.sameReading) { requested = nil }
        onChange()
    }

    func cancel() {
        listeners.forEach { $0.cancel() }
        listeners = []
        settling?.cancel()
        settling = nil
        lateWrite?.cancel()
        lateWrite = nil
    }

    private func settle() {
        settling = nil
        read()
        if let requested, readings.allSatisfy({ abs($0 - requested) <= Self.roundingTolerance }) {
            answer = readings
        } else {
            requested = nil
        }
        onChange()
    }

    private func writeWhenAllowed() {
        guard lateWrite == nil else { return }
        let wait = lastWrite + Self.writeInterval - scheduler.now
        guard wait > 0 else { return write() }
        lateWrite = scheduler.after(wait) { [weak self] in
            self?.lateWrite = nil
            self?.write()
        }
    }

    private func write() {
        guard let requested else { return }
        lastWrite = scheduler.now
        for element in elements { hal.set(scalar(element), of: device, to: Float32(requested)) }
    }

    private func read() {
        let scalars = elements.compactMap { hal.float(scalar($0), of: device) }
        // A device that is being unplugged stops answering. Its last values stay until it is gone.
        guard scalars.count == elements.count else { return }
        readings = scalars.map(Double.init)
        let levels = elements.compactMap { element in
            hal.float(AudioProperty(selector: kAudioDevicePropertyVolumeDecibels, scope: scope, element: element), of: device)
        }
        decibels = levels.isEmpty ? nil : levels.map(Double.init).reduce(0, +) / Double(levels.count)
    }

    private func scalar(_ element: AudioObjectPropertyElement) -> AudioProperty {
        AudioProperty(selector: kAudioDevicePropertyVolumeScalar, scope: scope, element: element)
    }
}

private extension [Double] {
    func isClose(to other: [Double], within tolerance: Double) -> Bool {
        count == other.count && zip(self, other).allSatisfy { abs($0 - $1) <= tolerance }
    }
}
