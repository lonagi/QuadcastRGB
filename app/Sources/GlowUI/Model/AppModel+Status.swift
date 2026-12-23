// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore

/// Something that keeps the light from working, with what to do about it.
enum LightProblem: Hashable {
    case busy(byOldScript: Bool)
    case failed(reason: String)
    /// The sound side of the mic is there, its light is not.
    case lightMissing
}

extension AppModel {
    /// Whether the picture shows a mic that is plugged in.
    var isConnected: Bool { link != .noMic || sound.isPresent }

    var micName: String {
        switch link {
        case .live(let mic), .busy(let mic), .failed(let mic, _): mic.name
        case .noMic, .connecting: sound.isPresent && !sound.name.isEmpty ? sound.name : .ui("mic.none")
        }
    }

    var problem: LightProblem? {
        switch link {
        case .busy: .busy(byOldScript: system.hasOldBackgroundScript())
        case .failed(_, let reason): .failed(reason: Self.details(of: reason))
        case .noMic: sound.isPresent ? .lightMissing : nil
        case .live, .connecting: nil
        }
    }

    /// An error code is the same in every language, the sentence around it is not.
    nonisolated static func details(of reason: String) -> String {
        if let code = reason.firstMatch(of: /0x[0-9A-Fa-f]+/) { return .ui("problem.usbError \(String(code.output))") }
        return Words.translated(reason)
    }

    /// One plain line for under the mic and the menu bar popover.
    var status: LocalizedStringResource {
        switch link {
        case .noMic: return sound.isPresent ? .ui("status.lightMissing") : .ui("status.noMic")
        case .connecting: return .ui("status.connecting")
        case .busy: return .ui("status.busy")
        case .failed: return .ui("status.failed")
        case .live: break
        }
        if reactionOnTrial != nil, settings.lightIsOn { return .ui("status.trial") }
        return switch decision.reason {
        case .switchedOff: .ui("status.off")
        case .screenAsleep: .ui("status.screenAsleep")
        case .muted: .ui("status.muted")
        case .onAir: .ui("status.onAir")
        case .scene: isMuted ? .ui("status.muted") : .ui("status.live")
        }
    }

    /// "Zoom and Chrome are using the mic", nil while nobody listens.
    var listenersText: String? {
        let names = sound.listeners.map(\.name)
        guard let first = names.first else { return nil }
        if names.count == 1 { return .ui("listeners.one \(first)") }
        return .ui("listeners.many \(names.formatted(.list(type: .and).locale(Words.locale)))")
    }

    func gainText(_ value: Double) -> String {
        guard let decibels = sound.gain?.decibels else { return "\(Int((value * 100).rounded()))%" }
        let number = decibels.formatted(
            .number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)).locale(Words.locale)
        )
        return .ui("unit.decibels \(number)")
    }
}
