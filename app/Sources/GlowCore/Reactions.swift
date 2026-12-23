// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// When the light stops showing the scene and tells what the mic is doing instead.
public struct Reactions: Codable, Hashable, Sendable {
    public struct Rule: Codable, Hashable, Sendable {
        public var isOn: Bool
        public var scene: LightScene
        public init(isOn: Bool, scene: LightScene) { self.isOn = isOn; self.scene = scene }
    }
    public var muted: Rule
    public var onAir: Rule
    public var offWhenScreenSleeps: Bool
    public init(muted: Rule, onAir: Rule, offWhenScreenSleeps: Bool = false) {
        self.muted = muted
        self.onAir = onAir
        self.offWhenScreenSleeps = offWhenScreenSleeps
    }

    /// Muted is on from the start, as on the mic itself: one dim white glow at the bottom, unlike any scene.
    /// On air is off, because it would replace the chosen scene for as long as somebody streams.
    public static let standard = Reactions(
        muted: Rule(isOn: true, scene: LightScene(
            id: LightScene.fixedID(0x10), name: "Muted",
            top: ZoneStyle(effect: .solid, colors: [.black]),
            bottom: ZoneStyle(effect: .solid, colors: [RGB(0xFF, 0xFF, 0xFF)]),
            brightness: 0.4
        )),
        onAir: Rule(isOn: false, scene: LightScene(
            id: LightScene.fixedID(0x11), name: "On air",
            top: ZoneStyle(effect: .solid, colors: [RGB(0xFF, 0x1E, 0x0A)])
        ))
    )
}

/// What decides the light at the moment.
public struct LightSituation: Hashable, Sendable {
    public var lightIsOn = true
    public var screenIsAsleep = false
    public var isMuted = false
    public var isOnAir = false
    public init() {}
}

public enum LightReason: Hashable, Sendable { case switchedOff, screenAsleep, muted, onAir, scene }

public struct LightDecision: Hashable, Sendable {
    /// nil: the light is off.
    public var scene: LightScene?
    public var reason: LightReason
    public init(scene: LightScene?, reason: LightReason) { self.scene = scene; self.reason = reason }

    /// Highest priority first: switched off, screen asleep, muted, on air, scene.
    public static func make(scene: LightScene, reactions: Reactions, situation: LightSituation) -> LightDecision {
        if !situation.lightIsOn { return LightDecision(scene: nil, reason: .switchedOff) }
        if situation.screenIsAsleep, reactions.offWhenScreenSleeps { return LightDecision(scene: nil, reason: .screenAsleep) }
        if situation.isMuted, reactions.muted.isOn { return LightDecision(scene: reactions.muted.scene, reason: .muted) }
        if situation.isOnAir, reactions.onAir.isOn { return LightDecision(scene: reactions.onAir.scene, reason: .onAir) }
        return LightDecision(scene: scene, reason: .scene)
    }
}
