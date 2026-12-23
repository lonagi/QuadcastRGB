// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore

/// The built-in scenes, the user's changes to them and the user's own scenes. Never empty.
struct SceneLibrary: Equatable {
    private(set) var changedBuiltIns: [UUID: LightScene] = [:]
    private(set) var hiddenBuiltIns: Set<UUID> = []
    private(set) var own: [LightScene] = []
    private(set) var selectedID: UUID

    init() { selectedID = LightScene.builtIn[0].id }

    /// Puts a library together from what was saved, in whatever state that is.
    init(saved: [LightScene], hiddenBuiltIns: Set<UUID>, selectedID: UUID?) {
        self.init()
        self.hiddenBuiltIns = hiddenBuiltIns.filter { LightScene.original($0) != nil }
        var known: Set<UUID> = []
        for scene in saved where known.insert(scene.id).inserted {
            if let original = LightScene.original(scene.id) {
                if scene != original { changedBuiltIns[scene.id] = scene }
            } else {
                own.append(scene)
            }
        }
        if scenes.isEmpty { self.hiddenBuiltIns = [] }
        self.selectedID = scenes.first { $0.id == selectedID }?.id ?? scenes[0].id
    }

    var scenes: [LightScene] {
        LightScene.builtIn.filter { !hiddenBuiltIns.contains($0.id) }.map { changedBuiltIns[$0.id] ?? $0 } + own
    }

    /// What has to be written to disk: untouched built-in scenes come with the app.
    var scenesToSave: [LightScene] { LightScene.builtIn.compactMap { changedBuiltIns[$0.id] } + own }

    var selected: LightScene { scenes.first { $0.id == selectedID } ?? scenes[0] }

    func isBuiltIn(_ id: UUID) -> Bool { LightScene.original(id) != nil }
    func isChangedBuiltIn(_ id: UUID) -> Bool { changedBuiltIns[id] != nil }
    var hasMissingBuiltIns: Bool { !hiddenBuiltIns.isEmpty }

    /// Finds a scene by the name on screen or by the English name of a built-in one, ignoring case.
    func scene(named name: String) -> LightScene? {
        func matches(_ candidate: String) -> Bool {
            candidate.compare(name, options: [.caseInsensitive, .widthInsensitive]) == .orderedSame
        }
        return scenes.first { matches($0.localizedName) } ?? scenes.first { matches($0.name) }
    }

    mutating func select(_ id: UUID) {
        if scenes.contains(where: { $0.id == id }) { selectedID = id }
    }

    mutating func update(_ scene: LightScene) {
        if let original = LightScene.original(scene.id) {
            changedBuiltIns[scene.id] = scene == original ? nil : scene
        } else if let index = own.firstIndex(where: { $0.id == scene.id }) {
            own[index] = scene
        }
    }

    /// Adds a copy under a free name and selects it.
    @discardableResult
    mutating func duplicate(_ id: UUID) -> LightScene? {
        guard var copy = scenes.first(where: { $0.id == id }) else { return nil }
        copy.name = freeName(basedOn: copy.localizedName)
        copy.id = UUID()
        own.append(copy)
        selectedID = copy.id
        return copy
    }

    /// An empty name gives a built-in scene its original name back and leaves other scenes as they are.
    mutating func rename(_ id: UUID, to name: String) {
        guard var scene = scenes.first(where: { $0.id == id }) else { return }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let original = LightScene.original(id), name.isEmpty || name == original.localizedName {
            scene.name = original.name
        } else if !name.isEmpty {
            scene.name = name
        }
        update(scene)
    }

    var canDelete: Bool { scenes.count > 1 }

    mutating func delete(_ id: UUID) {
        let before = scenes
        guard canDelete, let index = before.firstIndex(where: { $0.id == id }) else { return }
        if isBuiltIn(id) {
            // The user's changes stay, for when the scene is brought back.
            hiddenBuiltIns.insert(id)
        } else {
            own.removeAll { $0.id == id }
        }
        if selectedID == id { selectedID = scenes[min(index, scenes.count - 1)].id }
    }

    mutating func restoreOriginal(_ id: UUID) { changedBuiltIns[id] = nil }

    /// Brings deleted built-in scenes back. Changed ones keep the user's changes.
    mutating func bringBackBuiltIns() { hiddenBuiltIns = [] }

    private func freeName(basedOn name: String) -> String {
        let taken = Set(scenes.map(\.localizedName))
        var base = Substring(name)
        // "Desk 2" becomes "Desk 3", not "Desk 2 2".
        if let space = base.lastIndex(of: " "), Int(base[base.index(after: space)...]) != nil { base = base[..<space] }
        var number = 2
        while taken.contains("\(base) \(number)") { number += 1 }
        return "\(base) \(number)"
    }
}
