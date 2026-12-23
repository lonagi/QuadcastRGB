// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// Turns a scene into the colours of one moment. A pure function of time, so the mic,
/// the on-screen preview and the effect thumbnails can never disagree.
///
/// How the maths treats colour:
/// - A colour byte is an amount of light. The LEDs are linear, so 128 is half the light of 255,
///   but the eye sees that as about three quarters as bright.
/// - Brightness and fades therefore follow a square law (`Light.dimmed`), as theatre dimmers do:
///   half way on the slider looks half as bright.
/// - Two colours are mixed in OKLab (`Light.mixed`), so a fade moves evenly for the eye
///   and does not turn dark or grey in the middle.
/// - Everything stays in floating point until the very end and is rounded to bytes once.
///
/// Speed only sets periods. No effect flashes more than three times in one second,
/// the limit that is considered safe for people with photosensitive epilepsy.
public enum EffectRenderer {
    public static func frame(for scene: LightScene, at time: TimeInterval, voiceLevel: Double = 0) -> LightFrame {
        let brightness = unit(scene.brightness, orElse: 1)
        func color(_ zone: Zone) -> RGB {
            light(of: scene.style(for: zone), zone: zone, at: time, voiceLevel: voiceLevel).dimmed(to: brightness).rgb
        }
        return LightFrame(top: color(.top), bottom: color(.bottom))
    }

    /// One zone at full scene brightness.
    public static func color(of style: ZoneStyle, zone: Zone, at time: TimeInterval, voiceLevel: Double = 0) -> RGB {
        light(of: style, zone: zone, at: time, voiceLevel: voiceLevel).rgb
    }

    private static func light(of style: ZoneStyle, zone: Zone, at time: TimeInterval, voiceLevel: Double) -> Light {
        let palette = Palette(style.colors.prefix(style.effect.colorRange.upperBound))
        // Whole seconds of any real uptime fit; the limit only keeps absurd input away from Int conversions.
        let time = time.isFinite ? time.truncatingRemainder(dividingBy: 1e12) : 0
        let speed = Speed(style.speed)
        return switch style.effect {
        case .solid: palette[0]
        case .breathe: breathe(palette, speed, time)
        case .blink: blink(palette, speed, time)
        case .cycle: palette.loop(at: time / speed.period(slow: 7, fast: 0.5))
        case .wave: wave(palette, speed, zone, time)
        case .lightning: lightning(palette, speed, zone, time)
        case .candle: candle(palette, speed, zone, time)
        case .aurora: aurora(palette, speed, zone, time)
        case .voice: voice(palette, zone, level: unit(voiceLevel, orElse: 0))
        }
    }
}

// MARK: - Effects

extension EffectRenderer {
    /// One colour per breath: in a little faster than out. The light never goes fully out, because the step
    /// between off and the first visible level is the one the eye catches.
    private static func breathe(_ palette: Palette, _ speed: Speed, _ time: Double) -> Light {
        let (breath, phase) = split(time / speed.period(slow: 9, fast: 1.6))
        let inhale = 0.42
        let fullness = phase < inhale ? smoothstep(phase / inhale) : 1 - smoothstep((phase - inhale) / (1 - inhale))

        // The next colour comes in around the darkest moment, half before it and half after.
        let turn = 0.12
        let color = if phase < turn {
            palette[breath - 1].mixed(with: palette[breath], 0.5 + 0.5 * smoothstep(phase / turn))
        } else if phase > 1 - turn {
            palette[breath].mixed(with: palette[breath + 1], 0.5 * smoothstep((phase - 1 + turn) / turn))
        } else {
            palette[breath]
        }
        return color.dimmed(to: mix(0.12, 1, fullness))
    }

    /// On and off with soft edges a few hundredths of a second long: a lamp, not an alarm.
    private static func blink(_ palette: Palette, _ speed: Speed, _ time: Double) -> Light {
        let period = speed.period(slow: 3, fast: 0.4)
        let (index, phase) = split(time / period)
        let seconds = phase * period
        let level = smoothstep(seconds / 0.05) * (1 - smoothstep((seconds - period / 2) / 0.08))
        return palette[index].dimmed(to: level)
    }

    /// Both zones run through the palette, the bottom one most of a colour behind, so the light seems to run down the mic.
    private static func wave(_ palette: Palette, _ speed: Speed, _ zone: Zone, _ time: Double) -> Light {
        let lag = zone == .top ? 0 : 0.7
        return palette.loop(at: time / speed.period(slow: 5, fast: 0.35) - lag)
    }

    /// A dim cloud glow with strikes at irregular moments. Time is cut into slots with at most one strike each.
    private static func lightning(_ palette: Palette, _ speed: Speed, _ zone: Zone, _ time: Double) -> Light {
        let slot = speed.period(slow: 9, fast: 1.5)
        let fade = min(1.6, slot * 0.3)
        let current = split(time / slot).index
        let clouds = 0.14 + 0.1 * Noise.smooth(time / slot * 2, seed: zone == .top ? 11 : 12)
        var light = palette[0].dimmed(to: clouds)

        // A strike of the slot before can still be fading. Older ones are far below one step of the LED.
        for index in [current - 1, current] {
            func chance(_ seed: UInt64) -> Double { Noise.value(index, seed: seed) }
            guard chance(1) < 0.78 else { continue }
            let start = (Double(index) + 0.05 + 0.3 * chance(2)) * slot
            var level = stroke(age: time - start, fade: fade)
            if chance(3) < 0.6 {
                let second = stroke(age: time - start - mix(0.1, 0.24, chance(4)), fade: fade)
                level = max(level, second * mix(0.55, 0.95, chance(5)))
            }
            let nearest: Zone = chance(6) < 0.5 ? .top : .bottom
            let reach = zone == nearest ? 1 : mix(0.45, 0.75, chance(7))
            let color = palette[Int(chance(8) * Double(palette.count))]
            light = light.brightest(with: color.dimmed(to: level * reach * mix(0.75, 1, chance(9))))
        }
        return light
    }

    /// A flash that is up within one frame, drops quickly at first and then glows on for `fade` seconds.
    private static func stroke(age: Double, fade: Double) -> Double {
        let attack = 0.035
        guard age > 0 else { return 0 }
        guard age > attack else { return smoothstep(age / attack) }
        return 0.35 * exp(-(age - attack) / 0.08) + 0.65 * exp(-(age - attack) / fade)
    }

    /// Calm flicker, from time to time a draught almost takes the flame. The zones share most of the movement:
    /// it is one flame, seen at two heights. Brighter moments use the later colours of the palette.
    private static func candle(_ palette: Palette, _ speed: Speed, _ zone: Zone, _ time: Double) -> Light {
        let beat = time / speed.period(slow: 1.6, fast: 0.5)
        func flicker(_ seed: UInt64) -> Double {
            0.65 * Noise.smooth(beat, seed: seed) + 0.35 * Noise.smooth(beat * 2.7, seed: seed + 1)
        }
        let blend = 0.6 * flicker(21) + 0.4 * flicker(zone == .top ? 23 : 25)
        // Averaged noise stays near the middle; stretch it back to the full range.
        let flame = min(max((blend - 0.5) * 1.6 + 0.5, 0), 1)

        let slot = 7.0
        let (index, phase) = split(beat / slot)
        var draught = 0.0
        if Noise.value(index, seed: 27) < 0.65 {
            let age = (phase - mix(0.1, 0.7, Noise.value(index, seed: 28))) * slot
            let depth = mix(0.5, 1, Noise.value(index, seed: 29))
            draught = depth * smoothstep(age / 0.25) * (1 - smoothstep((age - 0.25) / 1.1))
        }
        let level = 0.64 + 0.36 * flame - 0.4 * draught
        return palette.ramp(at: flame * (1 - 0.7 * draught)).dimmed(to: level)
    }

    /// Slow curtains of colour. Each zone drifts at its own pace and wanders, so they meet and part but never move together.
    private static func aurora(_ palette: Palette, _ speed: Speed, _ zone: Zone, _ time: Double) -> Light {
        let beat = time / speed.period(slow: 24, fast: 3)
        let (pace, seed): (Double, UInt64) = zone == .top ? (1, 31) : (-0.73, 33)
        let position = beat * pace + 0.9 * Noise.smooth(beat * 1.3, seed: seed)
        let level = 0.72 + 0.28 * Noise.smooth(beat * 1.9, seed: seed + 1)
        return palette.loop(at: position).dimmed(to: level)
    }

    /// Silence is the first colour, loud is the last one. The bottom zone fills first and the top one follows,
    /// like a level meter with two lamps.
    private static func voice(_ palette: Palette, _ zone: Zone, level: Double) -> Light {
        // Below this a room is just being a room.
        let quiet = 0.03
        let loudness = max(level - quiet, 0) / (1 - quiet)
        let position = zone == .bottom ? 1 - pow(1 - loudness, 1.4) : pow(loudness, 1.4)
        return palette.ramp(at: position)
    }
}

// MARK: - Building blocks

/// A colour as amounts of light, 0...1 per channel, proportional to what the LED gives off.
struct Light: Equatable {
    var red: Double
    var green: Double
    var blue: Double

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(_ color: RGB) {
        self.init(red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255)
    }

    var rgb: RGB {
        func byte(_ value: Double) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
        return RGB(byte(red), byte(green), byte(blue))
    }

    /// `level` is how bright it should look, 0...1.
    func dimmed(to level: Double) -> Light {
        let factor = level * level
        return Light(red: red * factor, green: green * factor, blue: blue * factor)
    }

    /// Channel by channel, so overlapping lights never overexpose.
    func brightest(with other: Light) -> Light {
        Light(red: max(red, other.red), green: max(green, other.green), blue: max(blue, other.blue))
    }

    /// Mix through OKLab (Björn Ottosson, 2020), which takes linear light. `amount` 0 gives self, 1 gives `other`.
    func mixed(with other: Light, _ amount: Double) -> Light {
        guard self != other, amount > 0 else { return self }
        guard amount < 1 else { return other }
        let (a, b) = (cones, other.cones)
        // OKLab itself is one more matrix away. A linear mix comes out the same on either side of it.
        let long = cube(mix(a.long, b.long, amount))
        let medium = cube(mix(a.medium, b.medium, amount))
        let short = cube(mix(a.short, b.short, amount))
        return Light(
            red: 4.0767416621 * long - 3.3077115913 * medium + 0.2309699292 * short,
            green: -1.2684380046 * long + 2.6097574011 * medium - 0.3413193965 * short,
            blue: -0.0041960863 * long - 0.7034186147 * medium + 1.7076147010 * short
        ).clamped
    }

    private var cones: (long: Double, medium: Double, short: Double) {
        (cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue),
         cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue),
         cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue))
    }

    private var clamped: Light {
        Light(red: min(max(red, 0), 1), green: min(max(green, 0), 1), blue: min(max(blue, 0), 1))
    }
}

/// The colours of a style. Any index and any position is valid: they wrap around.
private struct Palette {
    private let colors: [Light]

    init(_ colors: ArraySlice<RGB>) { self.colors = colors.isEmpty ? [Light(.black)] : colors.map(Light.init) }

    var count: Int { colors.count }
    subscript(index: Int) -> Light { colors[(index % count + count) % count] }

    /// Endless run through all colours, one per unit.
    func loop(at position: Double) -> Light {
        let (index, phase) = split(position)
        // Slows down a little at every colour, so the chosen ones can be recognised.
        return self[index].mixed(with: self[index + 1], mix(phase, smoothstep(phase), 0.5))
    }

    /// From the first colour at 0 to the last one at 1.
    func ramp(at position: Double) -> Light {
        let place = min(max(position, 0), 1) * Double(count - 1)
        let index = min(Int(place), max(count - 2, 0))
        return self[index].mixed(with: self[min(index + 1, count - 1)], place - Double(index))
    }
}

private struct Speed {
    private let value: Double

    /// A new period moves an endless effect to another place in its loop. Steps of 5 % turn a drag
    /// of the speed slider into a few such jumps instead of a flicker.
    init(_ speed: Double) { value = (unit(speed, orElse: 0.5) * 20).rounded() / 20 }

    /// Seconds. Every step of the slider changes the pace by the same ratio.
    func period(slow: Double, fast: Double) -> Double { slow * pow(fast / slow, value) }
}

/// Randomness that is a function of its input: the same moment always looks the same, and nothing is stored.
private enum Noise {
    /// 0..<1 for a whole number.
    static func value(_ index: Int, seed: UInt64) -> Double {
        // SplitMix64
        var bits = UInt64(bitPattern: Int64(index)) &+ seed &* 0x9E37_79B9_7F4A_7C15
        bits = (bits ^ bits >> 30) &* 0xBF58_476D_1CE4_E5B9
        bits = (bits ^ bits >> 27) &* 0x94D0_49BB_1331_11EB
        return Double((bits ^ bits >> 31) >> 11) * 0x1p-53
    }

    /// 0...1, a smooth curve through a new random value at every whole number.
    static func smooth(_ x: Double, seed: UInt64) -> Double {
        let (index, phase) = split(x)
        return mix(value(index, seed: seed), value(index + 1, seed: seed), smoothstep(phase))
    }
}

/// The whole and the fractional part. The fraction is 0..<1 for negative numbers too.
private func split(_ value: Double) -> (index: Int, phase: Double) {
    let whole = value.rounded(.down)
    return (Int(whole), value - whole)
}

private func mix(_ a: Double, _ b: Double, _ amount: Double) -> Double { a + (b - a) * amount }
private func cube(_ value: Double) -> Double { value * value * value }

/// 0...1 with a soft start and a soft landing, clamped outside.
private func smoothstep(_ value: Double) -> Double {
    let t = min(max(value, 0), 1)
    return t * t * (3 - 2 * t)
}

/// Clamps to 0...1 and replaces NaN.
private func unit(_ value: Double, orElse fallback: Double) -> Double {
    value.isNaN ? fallback : min(max(value, 0), 1)
}
