// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore

extension LightScene {
    /// The built-in scene with this id, the way it came with the app.
    static func original(_ id: UUID) -> LightScene? { builtIn.first { $0.id == id } }

    /// Built-in scenes are translated until the user gives them a name of their own.
    var localizedName: String {
        guard let original = Self.original(id), original.name == name else { return name }
        return switch name {
        case "Studio red": .ui("scene.studioRed")
        case "Tungsten": .ui("scene.tungsten")
        case "Deep water": .ui("scene.deepWater")
        case "Northern lights": .ui("scene.northernLights")
        case "Campfire": .ui("scene.campfire")
        case "Storm": .ui("scene.storm")
        case "Rainbow": .ui("scene.rainbow")
        case "Voice meter": .ui("scene.voiceMeter")
        default: name
        }
    }
}

extension EffectKind {
    var title: LocalizedStringResource {
        switch self {
        case .solid: .ui("effect.solid")
        case .breathe: .ui("effect.breathe")
        case .blink: .ui("effect.blink")
        case .cycle: .ui("effect.cycle")
        case .wave: .ui("effect.wave")
        case .lightning: .ui("effect.lightning")
        case .candle: .ui("effect.candle")
        case .aurora: .ui("effect.aurora")
        case .voice: .ui("effect.voice")
        }
    }
}

extension ShortcutAction {
    var title: LocalizedStringResource {
        switch self {
        case .toggleMute: .ui("shortcut.toggleMute")
        case .pushToTalk: .ui("shortcut.pushToTalk")
        case .toggleLight: .ui("shortcut.toggleLight")
        }
    }
}
