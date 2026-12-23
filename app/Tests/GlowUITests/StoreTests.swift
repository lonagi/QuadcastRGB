// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
@testable import GlowUI
import Testing

@MainActor
final class StoreTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "quadcastlight-tests-\(UUID().uuidString)")

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func text(_ name: String) throws -> String { try String(contentsOf: folder.appending(path: name), encoding: .utf8) }
    private func write(_ text: String, to name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: folder.appending(path: name))
    }
    private var files: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.path())) ?? []).sorted() }

    private let sample: SavedState = {
        var state = SavedState()
        let copy = state.library.duplicate(LightScene.builtIn[2].id)!
        state.library.rename(copy.id, to: "Студия")
        var red = LightScene.builtIn[0]
        red.bottom = ZoneStyle(effect: .candle, colors: [RGB(1, 2, 3), RGB(4, 5, 6)], speed: 0.25)
        state.library.update(red)
        state.library.delete(LightScene.builtIn[5].id)
        state.reactions.onAir.isOn = true
        state.reactions.offWhenScreenSleeps = true
        state.settings.lockedGain = 0.75
        state.settings.shortcuts[.toggleMute] = KeyShortcut(keyCode: 46, modifiers: [.command, .option])
        state.settings.keepsDockIcon = false
        return state
    }()

    @Test func roundTrip() throws {
        let store = Store(folder: folder)
        store.save(sample)
        store.flush()
        #expect(Store(folder: folder).load() == sample)
        #expect(files == ["scenes.json", "settings.json"])
        #expect(try text("scenes.json").contains("\"version\" : 1"))
        #expect(try text("settings.json").contains("\"version\" : 1"))
    }

    @Test func nothingSavedGivesDefaults() {
        #expect(Store(folder: folder).load() == SavedState())
        #expect(files.isEmpty)
    }

    @Test func savesOnItsOwnAfterAPause() async throws {
        let store = Store(folder: folder, delay: .milliseconds(20))
        store.save(SavedState())
        store.save(sample)
        #expect(files.isEmpty)
        for _ in 0..<100 where files.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(Store(folder: folder).load() == sample)
    }

    @Test func damagedFileIsMovedAsideAndTheOtherOneStays() throws {
        let store = Store(folder: folder)
        store.save(sample)
        store.flush()
        try write("{ \"version\": 1, \"scenes\": [ {", to: "scenes.json")
        let loaded = Store(folder: folder).load()
        #expect(loaded.library == SceneLibrary())
        #expect(loaded.settings == sample.settings)
        #expect(files.count { $0.hasPrefix("scenes-damaged-") } == 1)
        #expect(!files.contains("scenes.json"))
    }

    @Test func unknownEffectLosesOnlyItsOwnScene() throws {
        let known = LightScene(name: "Known", top: ZoneStyle(effect: .solid, colors: [RGB(9, 9, 9)]))
        let future = """
        {"id":"\(UUID().uuidString)","name":"Future","brightness":1,"top":{"effect":"hologram","colors":["FFFFFF"],"speed":0.5}}
        """
        let knownText = String(decoding: try JSONEncoder().encode(known), as: UTF8.self)
        try write("{\"version\":1,\"hiddenBuiltIns\":[],\"scenes\":[\(future),\(knownText)]}", to: "scenes.json")
        let library = Store(folder: folder).load().library
        #expect(library.scenes == LightScene.builtIn + [known])
        #expect(files.count { $0.hasPrefix("scenes-unreadable-") } == 1, "the original is kept, the next save drops the scene")
    }

    @Test func unknownEffectInAReactionResetsOnlyThatReaction() throws {
        let store = Store(folder: folder)
        store.save(sample)
        store.flush()
        var json = try #require(try JSONSerialization.jsonObject(with: Data(text("settings.json").utf8)) as? [String: Any])
        var reactions = try #require(json["reactions"] as? [String: Any])
        reactions["muted"] = ["isOn": false, "scene": ["effect": "hologram"]]
        json["reactions"] = reactions
        try write(String(decoding: try JSONSerialization.data(withJSONObject: json), as: UTF8.self), to: "settings.json")
        let loaded = Store(folder: folder).load()
        #expect(loaded.reactions.muted == Reactions.standard.muted)
        #expect(loaded.reactions.onAir == sample.reactions.onAir)
        #expect(loaded.reactions.offWhenScreenSleeps)
        #expect(loaded.settings == sample.settings)
    }

    @Test func badSettingValuesFallBackOneByOne() throws {
        try write("""
        {"version":1,"settings":{"lightIsOn":"maybe","lockedGain":5,"keepsDefaultInput":true,"showsMenuBarIcon":false,
        "keepsDockIcon":false,"pushToTalkIsOn":true,"shortcuts":{"toggleMute":{"keyCode":46,"modifiers":0},"teleport":{"keyCode":1,"modifiers":256}}}}
        """, to: "settings.json")
        let settings = Store(folder: folder).load().settings
        #expect(settings.lightIsOn)
        #expect(settings.lockedGain == 1)
        #expect(settings.keepsDefaultInput)
        #expect(!settings.showsMenuBarIcon && !settings.keepsDockIcon, "no icon at all is a choice, not a mistake")
        #expect(settings.shortcuts.isEmpty, "a letter without modifiers would break typing")
        #expect(!settings.pushToTalkIsOn, "without a key the mic could never be opened")
    }

    @Test func fileFromANewerVersionIsKept() throws {
        try write("{\"version\":2,\"scenes\":[]}", to: "scenes.json")
        #expect(Store(folder: folder).load().library == SceneLibrary())
        #expect(files.count == 2)
    }

    @Test func demoStoreTouchesNothing() {
        let store = Store(folder: nil)
        store.save(sample)
        store.flush()
        #expect(store.load() == SavedState())
    }
}
