// SPDX-License-Identifier: GPL-2.0-only
import Foundation

enum ShortcutAction: String, CaseIterable, Codable, Sendable {
    case toggleMute, pushToTalk, toggleLight
}

struct AppSettings: Equatable, Sendable {
    var lightIsOn = true
    /// The gain to hold when other apps change it. nil: not holding.
    var lockedGain: Double?
    var keepsDefaultInput = false
    var pushToTalkIsOn = false
    /// Whether the mic was muted before push to talk took over. Saved, so a crash cannot leave the mic muted for good.
    var mutedBeforePushToTalk: Bool?
    /// Without this and the Dock icon the app is still there: a second start brings the window back.
    var showsMenuBarIcon = true
    /// false: the app is in the Dock only while its window is open.
    var keepsDockIcon = true
    var shortcuts: [ShortcutAction: KeyShortcut] = [:]
}

extension AppSettings: Codable {
    private enum CodingKeys: String, CodingKey {
        case lightIsOn, lockedGain, keepsDefaultInput, pushToTalkIsOn, mutedBeforePushToTalk
        case showsMenuBarIcon, keepsDockIcon, shortcuts
    }

    /// Reads every field on its own: one bad value must not reset the others.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        lightIsOn = values.readable(.lightIsOn) ?? lightIsOn
        lockedGain = values.readable(.lockedGain).map { (gain: Double) in min(max(gain, 0), 1) }
        keepsDefaultInput = values.readable(.keepsDefaultInput) ?? keepsDefaultInput
        pushToTalkIsOn = values.readable(.pushToTalkIsOn) ?? pushToTalkIsOn
        mutedBeforePushToTalk = values.readable(.mutedBeforePushToTalk)
        showsMenuBarIcon = values.readable(.showsMenuBarIcon) ?? showsMenuBarIcon
        keepsDockIcon = values.readable(.keepsDockIcon) ?? keepsDockIcon
        let saved: [String: IfReadable<KeyShortcut>] = values.readable(.shortcuts) ?? [:]
        for (name, shortcut) in saved {
            if let action = ShortcutAction(rawValue: name), let shortcut = shortcut.value, shortcut.problem == nil {
                shortcuts[action] = shortcut
            }
        }
        if shortcuts[.pushToTalk] == nil { pushToTalkIsOn = false }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(lightIsOn, forKey: .lightIsOn)
        try values.encodeIfPresent(lockedGain, forKey: .lockedGain)
        try values.encode(keepsDefaultInput, forKey: .keepsDefaultInput)
        try values.encode(pushToTalkIsOn, forKey: .pushToTalkIsOn)
        try values.encodeIfPresent(mutedBeforePushToTalk, forKey: .mutedBeforePushToTalk)
        try values.encode(showsMenuBarIcon, forKey: .showsMenuBarIcon)
        try values.encode(keepsDockIcon, forKey: .keepsDockIcon)
        try values.encode(Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.rawValue, $1) }), forKey: .shortcuts)
    }
}

/// A value that may not be readable, for example a scene with an effect from a newer version.
struct IfReadable<Value: Decodable>: Decodable {
    var value: Value?
    init(value: Value?) { self.value = value }
    init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}

extension IfReadable: Encodable where Value: Encodable {
    func encode(to encoder: Encoder) throws { try value?.encode(to: encoder) }
}

extension KeyedDecodingContainer {
    /// nil when the key is missing or the value makes no sense.
    func readable<Value: Decodable>(_ key: Key) -> Value? {
        (try? decodeIfPresent(IfReadable<Value>.self, forKey: key))?.value
    }
}
