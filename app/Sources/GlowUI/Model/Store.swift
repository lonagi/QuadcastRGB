// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore

struct SavedState: Equatable {
    var library = SceneLibrary()
    var reactions = Reactions.standard
    var settings = AppSettings()
}

/// Two JSON files in Application Support: scenes.json and settings.json.
@MainActor
final class Store {
    nonisolated static let version = 1

    /// nil: nothing is read or written (demo).
    private let folder: URL?
    private let delay: Duration
    private var pending: SavedState?
    private var saving: Task<Void, Never>?
    private var written: [String: Data] = [:]

    init(folder: URL?, delay: Duration = .milliseconds(600)) {
        self.folder = folder
        self.delay = delay
    }

    static var defaultFolder: URL {
        URL.applicationSupportDirectory.appending(path: "QuadCast Light", directoryHint: .isDirectory)
    }

    // MARK: Reading

    func load() -> SavedState {
        var state = SavedState()
        if let file: ScenesFile = read("scenes.json") {
            state.library = SceneLibrary(
                saved: file.scenes.compactMap(\.value).map(\.sanitized),
                hiddenBuiltIns: Set(file.hiddenBuiltIns), selectedID: file.selected
            )
            // The next save drops what this version cannot read, so keep the original.
            if file.version > Self.version || file.scenes.contains(where: { $0.value == nil }) {
                setAside("scenes.json", as: "unreadable", moving: false)
            }
        }
        if let file: SettingsFile = read("settings.json") {
            state.settings = file.settings
            state.reactions = file.reactions
            if file.version > Self.version { setAside("settings.json", as: "newer", moving: false) }
        }
        return state
    }

    private func read<File: Decodable>(_ name: String) -> File? {
        guard let folder, let data = try? Data(contentsOf: folder.appending(path: name)) else { return nil }
        do {
            return try JSONDecoder().decode(File.self, from: data)
        } catch {
            setAside(name, as: "damaged", moving: true)
            return nil
        }
    }

    private func setAside(_ name: String, as reason: String, moving: Bool) {
        guard let folder else { return }
        let file = folder.appending(path: name)
        let time = Date.now.formatted(Date.ISO8601FormatStyle(dateSeparator: .omitted, timeSeparator: .omitted))
        let base = file.deletingPathExtension().lastPathComponent
        let copy = folder.appending(path: "\(base)-\(reason)-\(time).json")
        if moving {
            try? FileManager.default.moveItem(at: file, to: copy)
        } else {
            try? FileManager.default.copyItem(at: file, to: copy)
        }
    }

    // MARK: Writing

    /// Saves a little later, so dragging a slider does not write a file for every step.
    func save(_ state: SavedState) {
        guard folder != nil else { return }
        pending = state
        guard saving == nil else { return }
        saving = Task { [weak self, delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    /// Writes what is still waiting. Called on its own after a pause and when the app quits.
    func flush() {
        saving?.cancel()
        saving = nil
        guard let state = pending else { return }
        pending = nil
        write(ScenesFile(state.library), to: "scenes.json")
        write(SettingsFile(settings: state.settings, reactions: state.reactions), to: "settings.json")
    }

    private func write(_ file: some Encodable, to name: String) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let folder, let data = try? encoder.encode(file), written[name] != data else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appending(path: name), options: .atomic)
            written[name] = data
        } catch {
            NSLog("QuadCast Light could not save %@: %@", name, error.localizedDescription)
        }
    }
}

private struct ScenesFile: Codable {
    var version = Store.version
    var selected: UUID?
    var hiddenBuiltIns: [UUID]
    var scenes: [IfReadable<LightScene>]

    init(_ library: SceneLibrary) {
        selected = library.selectedID
        hiddenBuiltIns = library.hiddenBuiltIns.sorted { $0.uuidString < $1.uuidString }
        scenes = library.scenesToSave.map(IfReadable.init(value:))
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decode(Int.self, forKey: .version)
        selected = values.readable(.selected)
        hiddenBuiltIns = (values.readable(.hiddenBuiltIns) as [IfReadable<UUID>]?)?.compactMap(\.value) ?? []
        scenes = try values.decode([IfReadable<LightScene>].self, forKey: .scenes)
    }
}

private struct SettingsFile: Codable {
    var version = Store.version
    var settings: AppSettings
    var reactions: Reactions

    private enum ReactionKeys: String, CodingKey { case muted, onAir, offWhenScreenSleeps }

    init(settings: AppSettings, reactions: Reactions) {
        self.settings = settings
        self.reactions = reactions
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decode(Int.self, forKey: .version)
        settings = values.readable(.settings) ?? AppSettings()
        reactions = .standard
        guard let saved = try? values.nestedContainer(keyedBy: ReactionKeys.self, forKey: .reactions) else { return }
        reactions.muted = saved.readable(.muted) ?? reactions.muted
        reactions.onAir = saved.readable(.onAir) ?? reactions.onAir
        reactions.offWhenScreenSleeps = saved.readable(.offWhenScreenSleeps) ?? reactions.offWhenScreenSleeps
        reactions.muted.scene = reactions.muted.scene.sanitized
        reactions.onAir.scene = reactions.onAir.scene.sanitized
    }
}
