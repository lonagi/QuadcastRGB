// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import Foundation

/// Listens to one input device, whatever the Mac's default input is. All calls return at once.
protocol MicCapture: AnyObject, Sendable {
    /// Starts over if it is already running. With `keepSeconds` above 0 it also records that much and then goes on
    /// with the level only.
    func start(device: AudioObjectID, keepSeconds: Double)
    func stop()
    /// Stops and hands over what was recorded.
    func finish(_ done: @escaping @MainActor (Recording) -> Void)
    /// Any thread, any rate.
    func read() -> TapReading
}

/// `MicCapture` on a real device.
///
/// It uses the device's own IO callback and not an audio unit: the samples arrive as the mic sends them, there is no
/// second device or converter involved. Starting and stopping USB audio takes a while (the driver has to open the
/// stream), so it happens on a serial queue and never blocks the window. The queue keeps "stop" and "start" in order.
///
/// @unchecked Sendable: `run` and `retired` are the only things that change. They are private and touched only on
/// `queue`, which every method below checks. (An actor on that queue would let the compiler prove it, but
/// `assumeIsolated` recognises a dispatch queue only from macOS 15 on and traps before that.)
final class InputTap: MicCapture, @unchecked Sendable {
    private struct Run {
        var device: AudioObjectID
        var callback: AudioDeviceIOProcID
        var state: UnsafeMutablePointer<TapState>
        /// The callback writes to this tap's `handoff`, so the tap lives until it is stopped, whoever lets go of it.
        var owner: InputTap
    }

    private let queue = DispatchQueue(label: "quadcastlight.audio-input", qos: .userInitiated)
    private let handoff = Handoff()
    private var run: Run?
    private var retired: [UnsafeMutablePointer<TapState>] = []

    func start(device: AudioObjectID, keepSeconds: Double) {
        queue.async { self.begin(device: device, keepSeconds: keepSeconds) }
    }

    func stop() {
        queue.async { self.halt() }
    }

    func finish(_ done: @escaping @MainActor (Recording) -> Void) {
        queue.async {
            let state = self.run?.state
            self.halt()
            let recording = state?.pointee.recording() ?? Recording()
            Task { @MainActor in done(recording) }
        }
    }

    func read() -> TapReading { handoff.read() }

    /// A failure shows as a reading that never moves, which the caller has to expect anyway: a device can also
    /// start fine and then send nothing.
    private func begin(device: AudioObjectID, keepSeconds: Double) {
        dispatchPrecondition(condition: .onQueue(queue))
        halt()
        guard let sampleRate = Self.floatSampleRate(of: device) else { return }
        let state = UnsafeMutablePointer<TapState>.allocate(capacity: 1)
        state.initialize(to: TapState(sampleRate: sampleRate, keepSeconds: keepSeconds, writer: handoff.writer))

        var callback: AudioDeviceIOProcID?
        guard AudioDeviceCreateIOProcID(device, micDidSendBuffer, state, &callback) == noErr, let callback else {
            state.pointee.destroy()
            state.deallocate()
            return
        }
        run = Run(device: device, callback: callback, state: state, owner: self)
        if AudioDeviceStart(device, callback) != noErr { halt() }
    }

    private func halt() {
        dispatchPrecondition(condition: .onQueue(queue))
        if let run {
            AudioDeviceStop(run.device, run.callback)
            AudioDeviceDestroyIOProcID(run.device, run.callback)
            self.run = nil
            // CoreAudio does not promise in writing that the last callback is over by now, for example when the
            // device was pulled out. The memory waits for much longer than a buffer lasts before it is freed.
            retired.append(run.state)
            queue.asyncAfter(deadline: .now() + 0.5) { self.freeOldestRetired() }
        }
        handoff.reset()
    }

    private func freeOldestRetired() {
        dispatchPrecondition(condition: .onQueue(queue))
        let state = retired.removeFirst()
        state.pointee.destroy()
        state.deallocate()
    }

    /// nil if the device is gone or another program switched it to a format without float samples.
    private static func floatSampleRate(of device: AudioObjectID) -> Double? {
        var streams = AudioProperty.streams(kAudioObjectPropertyScopeInput).address
        var stream = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(device, &streams, 0, nil, &size, &stream) == noErr else { return nil }

        var virtualFormat = AudioProperty(selector: kAudioStreamPropertyVirtualFormat).address
        var format = AudioStreamBasicDescription()
        size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        guard AudioObjectGetPropertyData(stream, &virtualFormat, 0, nil, &size, &format) == noErr,
              format.mFormatID == kAudioFormatLinearPCM, format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mBitsPerChannel == 32, format.mSampleRate > 0
        else { return nil }
        return format.mSampleRate
    }
}

/// Runs on the audio thread, see `TapState`.
private func micDidSendBuffer(
    _: AudioObjectID, _: UnsafePointer<AudioTimeStamp>, input: UnsafePointer<AudioBufferList>,
    _: UnsafePointer<AudioTimeStamp>, _: UnsafeMutablePointer<AudioBufferList>, _: UnsafePointer<AudioTimeStamp>,
    client: UnsafeMutableRawPointer?
) -> OSStatus {
    client?.assumingMemoryBound(to: TapState.self).pointee.consume(input)
    return noErr
}
