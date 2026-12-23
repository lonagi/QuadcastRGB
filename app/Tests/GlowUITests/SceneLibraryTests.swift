// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
@testable import GlowUI
import Testing

struct SceneLibraryTests {
    private let red = LightScene.builtIn[0]

    @Test func startsWithTheBuiltInScenes() {
        let library = SceneLibrary()
        #expect(library.scenes == LightScene.builtIn)
        #expect(library.selected == red)
        #expect(library.scenesToSave.isEmpty)
    }

    @Test func changedBuiltInSceneCanBeRestored() {
        var library = SceneLibrary()
        var changed = red
        changed.brightness = 0.3
        library.update(changed)
        #expect(library.selected == changed)
        #expect(library.isChangedBuiltIn(red.id))
        #expect(library.scenesToSave == [changed])

        library.restoreOriginal(red.id)
        #expect(library.selected == red)
        #expect(library.scenesToSave.isEmpty)
    }

    @Test func changingBackByHandCountsAsUnchanged() {
        var library = SceneLibrary()
        var changed = red
        changed.brightness = 0.3
        library.update(changed)
        library.update(red)
        #expect(!library.isChangedBuiltIn(red.id))
    }

    @Test func duplicateGetsAFreeNameAndIsSelected() throws {
        var library = SceneLibrary()
        let firstCopy = library.duplicate(red.id)
        let first = try #require(firstCopy)
        #expect(first.name == red.localizedName + " 2")
        #expect(library.selected == first)
        let secondCopy = library.duplicate(first.id)
        let second = try #require(secondCopy)
        #expect(second.name == red.localizedName + " 3")
        #expect(library.scenes.count == LightScene.builtIn.count + 2)
        #expect(Set(library.scenes.map(\.id)).count == library.scenes.count)
    }

    @Test func deletingSelectsTheNeighbour() {
        var library = SceneLibrary()
        library.select(LightScene.builtIn[1].id)
        library.delete(LightScene.builtIn[1].id)
        #expect(library.selected == LightScene.builtIn[2])
        library.select(LightScene.builtIn.last!.id)
        library.delete(LightScene.builtIn.last!.id)
        #expect(library.selected == library.scenes.last)
        #expect(library.hasMissingBuiltIns)
        library.bringBackBuiltIns()
        #expect(library.scenes == LightScene.builtIn)
    }

    @Test func deletedBuiltInSceneComesBackWithItsChanges() {
        var library = SceneLibrary()
        var changed = red
        changed.brightness = 0.33
        library.update(changed)
        library.delete(red.id)
        #expect(!library.scenes.contains { $0.id == red.id })
        library.bringBackBuiltIns()
        #expect(library.scenes.first { $0.id == red.id } == changed)
    }

    @Test func lastSceneCannotBeDeleted() {
        var library = SceneLibrary()
        for scene in library.scenes { library.delete(scene.id) }
        #expect(library.scenes.count == 1)
        #expect(!library.canDelete)
    }

    @Test func renaming() {
        var library = SceneLibrary()
        library.rename(red.id, to: "  Podcast ")
        #expect(library.selected.localizedName == "Podcast")
        library.rename(red.id, to: "   ")
        #expect(library.selected == red)
        let copy = library.duplicate(red.id)!
        library.rename(copy.id, to: "")
        #expect(library.selected.name == copy.name)
    }

    @Test func findsScenesByNameWhateverTheCase() {
        var library = SceneLibrary()
        library.rename(library.duplicate(red.id)!.id, to: "Ночной эфир")
        #expect(library.scene(named: "ночной ЭФИР")?.name == "Ночной эфир")
        #expect(library.scene(named: "deep WATER")?.id == LightScene.builtIn[2].id)
        #expect(library.scene(named: "nothing like this") == nil)
    }

    @Test func survivesNonsenseFromDisk() {
        let own = LightScene(name: "Mine", top: ZoneStyle(effect: .solid, colors: [.black]))
        let everything = Set(LightScene.builtIn.map(\.id))
        let library = SceneLibrary(saved: [own, own], hiddenBuiltIns: everything, selectedID: UUID())
        #expect(library.scenes == [own])
        #expect(library.selected == own)
        #expect(!SceneLibrary(saved: [], hiddenBuiltIns: everything, selectedID: nil).scenes.isEmpty)
    }
}

struct SceneEditingTests {
    private var scene = LightScene(name: "Test", top: ZoneStyle(effect: .solid, colors: [RGB(255, 0, 0)]))

    @Test(arguments: EffectKind.allCases) func everyEffectGetsAnAllowedNumberOfColors(effect: EffectKind) {
        for count in [1, 2, 10] {
            var scene = scene
            scene.top = ZoneStyle(effect: count == 1 ? .solid : .cycle, colors: (0..<count).map { RGB(UInt8($0 * 20), 0, 255) })
            var memory = StyleMemory()
            memory.setEffect(effect, in: &scene, zone: .top)
            #expect(scene.top.effect == effect)
            #expect(effect.colorRange.contains(scene.top.colors.count))
        }
    }

    @Test mutating func goingBackToAnEffectBringsItsColorsBack() {
        var memory = StyleMemory()
        let rainbow = LightScene.builtIn[6].top
        scene.top = rainbow
        memory.setEffect(.solid, in: &scene, zone: .top)
        #expect(scene.top.colors.count == 1)
        memory.setEffect(.cycle, in: &scene, zone: .top)
        #expect(scene.top == rainbow)
    }

    @Test mutating func splittingKeepsTheLightAndLinkingRemembersTheBottom() {
        var memory = StyleMemory()
        memory.setLinked(false, in: &scene)
        #expect(scene.bottom == scene.top)
        scene.editStyle(of: .bottom) { $0.colors = [RGB(0, 0, 255)] }
        #expect(scene.top.colors == [RGB(255, 0, 0)])
        memory.setLinked(true, in: &scene)
        #expect(scene.bottom == nil)
        memory.setLinked(false, in: &scene)
        #expect(scene.bottom?.colors == [RGB(0, 0, 255)])
    }

    @Test mutating func editingAZoneOfALinkedSceneChangesBoth() {
        scene.editStyle(of: .bottom) { $0.speed = 0.9 }
        #expect(scene.top.speed == 0.9)
        #expect(scene.bottom == nil)
    }

    @Test func newColorsDifferEvenFromGrey() {
        for base in [RGB(255, 255, 255), .black, RGB(128, 128, 128), RGB(255, 30, 10)] {
            #expect(Palette.next(after: [base]) != base)
            #expect(Set(Palette.colors(for: .wave, from: [base])).count == 3)
        }
    }

    @Test func sanitizingClampsValues() {
        var wild = scene
        wild.brightness = 7
        wild.top.speed = -3
        wild.top.colors = []
        wild.bottom = ZoneStyle(effect: .voice, colors: Array(repeating: RGB(1, 2, 3), count: 9))
        let clean = wild.sanitized
        #expect(clean.brightness == 1)
        #expect(clean.top.speed == 0)
        #expect(!clean.top.colors.isEmpty)
        #expect(clean.bottom?.colors.count == 4)
    }
}
