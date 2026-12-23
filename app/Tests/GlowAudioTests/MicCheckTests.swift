// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import Testing
@testable import GlowAudio

@MainActor
struct MicCheckTests {
    private func started() -> Rig {
        let rig = Rig()
        rig.start()
        rig.service.startMicCheck()
        return rig
    }

    private func record(_ rig: Rig, seconds: Double) {
        for _ in 0..<Int((seconds / 0.1).rounded()) {
            rig.recorder.receive(seconds: 0.1)
            rig.scheduler.advance(by: 0.1)
        }
    }

    private func isFailed(_ rig: Rig, _ reason: MicCheckFailure) -> Bool {
        rig.service.micCheck == .failed(reason.rawValue)
    }

    @Test func recordsFiveSecondsAndPlaysThemBack() {
        let rig = started()
        #expect(rig.service.micCheck == .recording(secondsLeft: 5))
        #expect(rig.recorder.device == 186)
        #expect(rig.recorder.keepSeconds == 5)
        record(rig, seconds: 2)
        guard case .recording(let left) = rig.service.micCheck else { Issue.record("not recording"); return }
        #expect(abs(left - 3) < 0.001)
        #expect((19...22).contains(rig.changes), "about ten reports a second")

        record(rig, seconds: 3)
        #expect(rig.service.micCheck == .playing(progress: 0))
        #expect(rig.player.played == rig.recorder.recording)
        #expect(rig.recorder.device == nil, "the mic is free while it plays")

        rig.player.progress = 0.5
        rig.scheduler.advance(by: 0.1)
        #expect(rig.service.micCheck == .playing(progress: 0.5))
        rig.player.progress = nil
        rig.scheduler.advance(by: 0.1)
        #expect(rig.service.micCheck == .idle)
        rig.scheduler.advance(by: 10)
        #expect(rig.scheduler.plannedCount == 0, "no timer is left behind")
    }

    @Test func aSecondStartChangesNothing() {
        let rig = started()
        record(rig, seconds: 1)
        let phase = rig.service.micCheck
        rig.service.startMicCheck()
        #expect(rig.recorder.starts == 1)
        #expect(rig.service.micCheck == phase)
        record(rig, seconds: 4)
        rig.service.startMicCheck()
        #expect(rig.recorder.starts == 1, "also not while it plays")
    }

    @Test func canBeCancelledAtAnyMoment() {
        let rig = started()
        record(rig, seconds: 1)
        rig.service.cancelMicCheck()
        #expect(rig.service.micCheck == .idle)
        #expect(rig.recorder.device == nil)

        rig.service.startMicCheck()
        record(rig, seconds: 5)
        rig.service.cancelMicCheck()
        #expect(rig.service.micCheck == .idle)
        #expect(rig.player.progress == nil)
    }

    @Test func aLateRecordingOfACancelledCheckIsDropped() {
        let rig = started()
        rig.recorder.holdsAnswer = true
        record(rig, seconds: 5)
        rig.service.cancelMicCheck()
        rig.recorder.heldAnswer?()
        #expect(rig.service.micCheck == .idle)
        #expect(rig.player.played == nil)
    }

    @Test func unpluggingStopsTheRecordingButNotThePlayback() {
        let rig = started()
        record(rig, seconds: 1)
        rig.unplug()
        #expect(isFailed(rig, .unplugged))
        #expect(rig.recorder.device == nil)

        rig.plugIn()
        rig.scheduler.advance(by: 2)
        rig.service.startMicCheck()
        record(rig, seconds: 5)
        rig.unplug()
        #expect(rig.service.micCheck == .playing(progress: 0))
    }

    @Test func aNewSampleRateSpoilsTheRecording() {
        let rig = started()
        rig.service.setMetering(true)
        rig.hal.notify(.sampleRate, of: 186)
        #expect(rig.service.micCheck == .recording(secondsLeft: 5), "announced, but nothing changed")
        #expect(rig.meter.starts == 1)
        rig.hal.put(.double(96000), .sampleRate, of: 186)
        #expect(isFailed(rig, .changed))
        #expect(rig.meter.starts == 2)
    }

    @Test func aMicThatSendsNothingIsReported() {
        let rig = started()
        rig.scheduler.advance(by: 1.5)
        #expect(rig.service.micCheck == .recording(secondsLeft: 5))
        rig.scheduler.advance(by: 1)
        #expect(isFailed(rig, .noSound))
    }

    @Test func silenceIsReportedInsteadOfPlayed() {
        let rig = started()
        rig.recorder.recording = Recording(samples: [0, 0, 0.00001], sampleRate: 48000)
        record(rig, seconds: 5)
        #expect(isFailed(rig, .silence))
        #expect(rig.player.played == nil)
    }

    @Test func aBrokenPlayerIsReported() {
        let rig = started()
        rig.player.works = false
        record(rig, seconds: 5)
        #expect(isFailed(rig, .playback))
    }

    @Test func needsPermissionAndAMic() {
        let rig = Rig(connected: false)
        rig.start()
        rig.service.startMicCheck()
        #expect(isFailed(rig, .noMic))
        rig.permission.status = .notAsked
        rig.service.startMicCheck()
        #expect(isFailed(rig, .notAllowed))
        #expect(rig.recorder.starts == 0)
        rig.service.cancelMicCheck()
        #expect(rig.service.micCheck == .idle)
    }
}
