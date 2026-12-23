// SPDX-License-Identifier: GPL-2.0-only
import Testing
@testable import GlowCore

struct LightDecisionTests {
    private let scene = LightScene(name: "Mine", top: ZoneStyle(effect: .solid, colors: [RGB(1, 2, 3)]))

    private func situation(lightIsOn: Bool = true, asleep: Bool = false, muted: Bool = false, onAir: Bool = false) -> LightSituation {
        var situation = LightSituation()
        situation.lightIsOn = lightIsOn
        situation.screenIsAsleep = asleep
        situation.isMuted = muted
        situation.isOnAir = onAir
        return situation
    }

    private func decide(_ situation: LightSituation, muted: Bool = true, onAir: Bool = true, screen: Bool = true) -> LightDecision {
        var reactions = Reactions.standard
        reactions.muted.isOn = muted
        reactions.onAir.isOn = onAir
        reactions.offWhenScreenSleeps = screen
        return LightDecision.make(scene: scene, reactions: reactions, situation: situation)
    }

    /// Every situation with all reactions on.
    @Test(arguments: [true, false], [true, false])
    func priority(asleep: Bool, muted: Bool) {
        for onAir in [true, false] {
            let off = decide(situation(lightIsOn: false, asleep: asleep, muted: muted, onAir: onAir))
            #expect(off == LightDecision(scene: nil, reason: .switchedOff))

            let on = decide(situation(asleep: asleep, muted: muted, onAir: onAir))
            let expected: LightDecision = if asleep {
                LightDecision(scene: nil, reason: .screenAsleep)
            } else if muted {
                LightDecision(scene: Reactions.standard.muted.scene, reason: .muted)
            } else if onAir {
                LightDecision(scene: Reactions.standard.onAir.scene, reason: .onAir)
            } else {
                LightDecision(scene: scene, reason: .scene)
            }
            #expect(on == expected)
        }
    }

    @Test func aReactionThatIsOffLetsTheNextOneThrough() {
        let everything = situation(asleep: true, muted: true, onAir: true)
        #expect(decide(everything, screen: false).reason == .muted)
        #expect(decide(everything, muted: false, screen: false).reason == .onAir)
        #expect(decide(everything, muted: false, onAir: false, screen: false) == LightDecision(scene: scene, reason: .scene))
    }

    @Test func standardReactions() {
        let standard = Reactions.standard
        #expect(standard.muted.isOn)
        #expect(!standard.onAir.isOn)
        #expect(!standard.offWhenScreenSleeps)

        let muted = EffectRenderer.frame(for: standard.muted.scene, at: 0)
        #expect(muted.top == .black)
        #expect(muted.bottom.red == muted.bottom.green && muted.bottom.green == muted.bottom.blue)
        #expect((20...80).contains(muted.bottom.red), "dim, but not dark")
        #expect(EffectRenderer.frame(for: standard.onAir.scene, at: 0).top == RGB(0xFF, 0x1E, 0x0A))
        #expect(!LightScene.builtIn.contains { EffectRenderer.frame(for: $0, at: 0) == muted })
    }
}
