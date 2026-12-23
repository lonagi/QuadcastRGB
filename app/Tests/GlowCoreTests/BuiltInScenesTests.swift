// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import Testing
@testable import GlowCore

struct BuiltInScenesTests {
    @Test func namesAndOrder() {
        #expect(LightScene.builtIn.map(\.name) == [
            "Studio red", "Tungsten", "Deep water", "Northern lights", "Campfire", "Storm", "Rainbow", "Voice meter",
        ])
    }

    /// Saved settings refer to these. A changed id would lose people's selection.
    @Test func idsNeverChange() {
        #expect(LightScene.builtIn.map(\.id.uuidString) == (1...8).map { "6C0E3A52-91D4-4B7F-A825-474C4F57000\($0)" })
        #expect(Reactions.standard.muted.scene.id.uuidString == "6C0E3A52-91D4-4B7F-A825-474C4F570010")
        #expect(Reactions.standard.onAir.scene.id.uuidString == "6C0E3A52-91D4-4B7F-A825-474C4F570011")
    }

    @Test(arguments: LightScene.builtIn)
    func isComplete(scene: LightScene) throws {
        #expect(scene.top.effect.colorRange.contains(scene.top.colors.count))
        #expect(scene.zonesAreLinked)
        #expect(scene.brightness == 1)
        #expect(try JSONDecoder().decode(LightScene.self, from: JSONEncoder().encode(scene)) == scene)
    }

    @Test func onlyTheVoiceMeterNeedsTheMicrophone() {
        #expect(LightScene.builtIn.filter(\.needsVoiceLevel).map(\.name) == ["Voice meter"])
    }
}
