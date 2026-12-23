// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// The mic has two groups of LEDs that can show different colours.
public enum Zone: String, Codable, CaseIterable, Sendable { case top, bottom }

public enum EffectKind: String, Codable, CaseIterable, Sendable {
    case solid, breathe, blink, cycle, wave, lightning, candle, aurora
    /// Follows how loud you speak: the first colour is silence, the last one is loud.
    case voice

    public var isAnimated: Bool { self != .solid }
    public var needsVoiceLevel: Bool { self == .voice }
    /// How many colours the effect can use.
    public var colorRange: ClosedRange<Int> {
        switch self {
        case .solid: 1...1
        case .cycle, .wave, .aurora: 2...10
        case .voice: 2...4
        case .breathe, .blink, .lightning, .candle: 1...10
        }
    }
}

/// What one zone shows.
public struct ZoneStyle: Codable, Hashable, Sendable {
    public var effect: EffectKind
    /// Never empty. An effect with fewer colours than it needs repeats the ones it has.
    public var colors: [RGB]
    /// 0 is the slowest, 1 the fastest. Ignored by solid.
    public var speed: Double

    public init(effect: EffectKind, colors: [RGB], speed: Double = 0.5) {
        self.effect = effect
        self.colors = colors.isEmpty ? [RGB(255, 0, 0)] : colors
        self.speed = speed
    }
}

/// A saved look for the whole mic.
public struct LightScene: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var top: ZoneStyle
    /// nil means the bottom zone follows the top one.
    public var bottom: ZoneStyle?
    /// 0...1, applied to both zones.
    public var brightness: Double

    public init(id: UUID = UUID(), name: String, top: ZoneStyle, bottom: ZoneStyle? = nil, brightness: Double = 1) {
        self.id = id
        self.name = name
        self.top = top
        self.bottom = bottom
        self.brightness = brightness
    }

    public var zonesAreLinked: Bool { bottom == nil }
    public func style(for zone: Zone) -> ZoneStyle { zone == .top ? top : (bottom ?? top) }
    public var needsVoiceLevel: Bool { top.effect.needsVoiceLevel || (bottom?.effect.needsVoiceLevel ?? false) }
    public var isAnimated: Bool { top.effect.isAnimated || (bottom?.effect.isAnimated ?? false) }
}

/// The colours of both zones at one moment.
public struct LightFrame: Hashable, Sendable {
    public var top: RGB
    public var bottom: RGB
    public init(top: RGB, bottom: RGB) { self.top = top; self.bottom = bottom }
    public static let off = LightFrame(top: .black, bottom: .black)
}
