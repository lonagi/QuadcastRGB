// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import Testing
@testable import GlowAudio

struct RestorePolicyTests {
    /// Runs the policy against changes at the given moments and returns how long each one lasted.
    private func delays(changesAt times: [Double]) -> [Double] {
        var policy = RestorePolicy()
        return times.map { time in
            let wait = policy.wait(at: time)
            policy.noteTry(at: time + wait)
            return wait
        }
    }

    /// The worst minutes found in 433 logged changes: 3 in 10 s, 9 in 60 s, 13 in 120 s.
    @Test func automaticGainIsAlwaysUndoneAtOnce() {
        let burst = [0, 2.5, 9, 16, 24, 31, 40, 48, 57, 72, 88, 103, 119]
        #expect(delays(changesAt: burst) == burst.map { _ in 0 })
    }

    @Test func aStubbornOpponentGetsFewerAndFewerTries() {
        var policy = RestorePolicy()
        var now = 0.0
        var tries: [Double] = []
        while now < 600 {
            now += policy.wait(at: now)
            policy.noteTry(at: now)
            tries.append(now)
            now += 0.001
        }
        #expect(tries.prefix(6).allSatisfy { $0 < 0.1 })
        #expect(tries.count < 20, "10 minutes, got \(tries.count) tries")
        let gaps = zip(tries.dropFirst(6), tries.dropFirst(5)).map { ($0 - $1).rounded() }
        #expect(gaps.prefix(5) == [5, 10, 20, 40, 60])
        #expect(gaps.dropFirst(5).allSatisfy { $0 == 60 })
    }

    @Test func peaceStartsAFreshStory() {
        var policy = RestorePolicy()
        for _ in 0..<7 { policy.noteTry(at: 0) }
        #expect(policy.wait(at: 1) == 9)
        #expect(policy.wait(at: 61) == 0)
        policy.noteTry(at: 61)
        #expect(policy.wait(at: 62) == 0)
    }
}

@MainActor
struct GainLockTests {
    @Test func putsTheGainBackAtOnce() {
        let rig = Rig()
        rig.start()
        rig.service.lockedGain = 0.8
        #expect(rig.gain == 0.8)
        rig.scheduler.advance(by: 10)
        rig.someoneSetsGain(0.3)
        #expect(rig.gain == 0.8)
        #expect(rig.service.state.gain?.value == 0.8)
    }

    @Test func oneChangedChannelIsEnough() {
        let rig = Rig()
        rig.service.lockedGain = 1
        rig.start()
        rig.hal.put(.float(0.5), .gain(2), of: 186)
        rig.scheduler.settle()
        #expect(rig.hal.float(.gain(2), of: 186) == 1)
    }

    @Test func writesNothingWhenTheGainIsRight() {
        let rig = Rig()
        rig.service.lockedGain = 1
        rig.start()
        rig.hal.notify(.gain(1), of: 186)
        rig.scheduler.advance(by: 300)
        #expect(rig.hal.writes.isEmpty)
    }

    @Test func acceptsWhatTheDeviceMakesOfTheValue() {
        let rig = Rig()
        rig.hal.rounding = { ($0 * 15).rounded() / 15 }
        rig.start()
        rig.service.lockedGain = 0.5
        rig.scheduler.advance(by: 600)
        #expect(rig.hal.writes(to: .gain(1)).count == 1)
        #expect(rig.service.state.gain?.value == 0.5)
    }

    @Test func movesAlongWithTheUsersOwnSlider() {
        let rig = Rig()
        rig.hal.answerDelay = 0.05
        rig.service.lockedGain = 1
        rig.start()
        for step in 1...50 {
            rig.service.setGain(1 - Double(step) / 100)
            rig.scheduler.advance(by: 0.01)
        }
        #expect(rig.hal.writes(to: .gain(1)).count < 20)
        rig.scheduler.advance(by: 10)
        #expect(rig.service.lockedGain == 0.5)
        #expect(rig.gain == 0.5)
        #expect(!rig.hal.writes(to: .gain(1)).contains(.float(1)), "the lock never fought the slider")
    }

    /// The owner of the first QuadCast runs exactly such a guard: whatever happens, back to 100%.
    @Test(arguments: [0.0, 0.01, 2, 5]) func neverLoopsAgainstAnotherGuard(reaction: Double) {
        let rig = Rig()
        rig.start()
        rig.hal.afterWrite = { [unowned rig] key in
            guard key.property == .gain(2) else { return }
            _ = rig.scheduler.after(reaction) { rig.someoneSetsGain(1) }
        }
        rig.service.lockedGain = 0.6
        rig.scheduler.advance(by: 120)
        rig.hal.forgetWrites()
        rig.scheduler.advance(by: 600)
        let tries = rig.hal.writes(to: .gain(1)).count
        #expect((1...12).contains(tries), "still trying, but rarely: \(tries) in 10 minutes")

        // The other guard is switched off: the lock wins by itself.
        rig.hal.afterWrite = nil
        rig.scheduler.advance(by: 70)
        #expect(rig.gain == 0.6)
    }

    @Test func nilStopsGuarding() {
        let rig = Rig()
        rig.service.lockedGain = 1
        rig.start()
        rig.service.lockedGain = nil
        rig.someoneSetsGain(0.3)
        rig.scheduler.advance(by: 100)
        #expect(rig.gain == 0.3)
    }

    @Test func locksAgainAfterAReplug() {
        let rig = Rig()
        rig.service.lockedGain = 0.5
        rig.start()
        rig.unplug()
        rig.plugIn(input: 190, output: 191)
        rig.scheduler.advance(by: 2)
        #expect(rig.hal.float(.gain(1), of: 190) == 0.5)
    }
}

@MainActor
struct DefaultInputTests {
    private func defaultInput(_ rig: Rig) -> UInt32? { rig.hal.number(.defaultInput, of: .system) }

    @Test func leavesTheInputAloneUnlessAsked() {
        let rig = Rig()
        rig.start()
        rig.hal.put(.number(Rig.airPods), .defaultInput)
        rig.scheduler.advance(by: 100)
        #expect(rig.hal.writes.isEmpty)
        #expect(!rig.service.state.isDefaultInput)
    }

    @Test func takesTheInputBackFromHeadphones() {
        let rig = Rig()
        rig.service.keepsDefaultInput = true
        rig.start()
        #expect(defaultInput(rig) == 186)
        #expect(rig.service.state.isDefaultInput)
        rig.hal.put(.number(Rig.airPods), .defaultInput)
        rig.scheduler.advance(by: 0.5)
        #expect(defaultInput(rig) == 186)
        #expect(rig.service.state.isDefaultInput)
    }

    @Test func alsoAfterAReplug() {
        let rig = Rig()
        rig.service.keepsDefaultInput = true
        rig.start()
        rig.unplug()
        rig.hal.put(.number(Rig.builtIn), .defaultInput)
        rig.scheduler.advance(by: 100)
        #expect(defaultInput(rig) == Rig.builtIn, "no mic, no fight")
        rig.plugIn(input: 190, output: 191)
        rig.scheduler.advance(by: 1)
        #expect(defaultInput(rig) == 190)
    }

    @Test func neverLoopsAgainstAnotherProgram() {
        let rig = Rig()
        rig.start()
        rig.hal.afterWrite = { [unowned rig] key in
            if key.property == .defaultInput { rig.hal.put(.number(Rig.airPods), .defaultInput) }
        }
        rig.service.keepsDefaultInput = true
        rig.scheduler.advance(by: 120)
        rig.hal.forgetWrites()
        rig.scheduler.advance(by: 600)
        #expect((1...12).contains(rig.hal.writes(to: .defaultInput).count))
    }

    @Test func aSilentRefusalIsTriedAgainSlowly() {
        let rig = Rig()
        rig.start()
        rig.hal.ignoresWrites = true
        rig.service.keepsDefaultInput = true
        rig.scheduler.advance(by: 600)
        #expect((6...25).contains(rig.hal.writes(to: .defaultInput).count))
    }
}
