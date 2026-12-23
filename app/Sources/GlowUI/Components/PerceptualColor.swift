// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore

/// A colour in OKLab. Used to lighten a colour without shifting its hue: mixing blue with white in sRGB turns it purple.
struct PerceptualColor: Sendable, Equatable {
    var lightness: Double
    var a: Double
    var b: Double

    init(_ color: RGB) {
        let (red, green, blue) = color.linear
        let l = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
        let m = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
        let s = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
        lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    }

    /// The nearest colour a display can show: chroma gives way, lightness and hue stay.
    var rgb: RGB {
        if let exact = displayable(chroma: 1) { return exact }
        var low = 0.0, high = 1.0
        for _ in 0..<10 {
            let middle = (low + high) / 2
            if displayable(chroma: middle) == nil { high = middle } else { low = middle }
        }
        return displayable(chroma: low) ?? RGB(255, 255, 255)
    }

    private func displayable(chroma: Double) -> RGB? {
        let l = pow(lightness + (0.3963377774 * a + 0.2158037573 * b) * chroma, 3)
        let m = pow(lightness - (0.1055613458 * a + 0.0638541728 * b) * chroma, 3)
        let s = pow(lightness - (0.0894841775 * a + 1.2914855480 * b) * chroma, 3)
        let channels = [
            4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
        ]
        guard channels.allSatisfy({ (-0.002...1.002).contains($0) }) else { return nil }
        return RGB(linear: (channels[0], channels[1], channels[2]))
    }
}

extension LightFrame {
    /// The frame as the eye sees it on the mic. Its bytes are amounts of LED light, a display expects gamma encoded values:
    /// drawn as they are, dimmed light would look far darker on the screen than on the desk. Full power stays the same.
    var onScreen: LightFrame {
        func lifted(_ color: RGB) -> RGB {
            let peak = Double(max(color.red, color.green, color.blue)) / 255
            guard peak > 0 else { return color }
            func lift(_ value: UInt8) -> UInt8 { UInt8(min(Double(value) / peak.squareRoot(), 255).rounded()) }
            return RGB(lift(color.red), lift(color.green), lift(color.blue))
        }
        return LightFrame(top: lifted(top), bottom: lifted(bottom))
    }
}

extension RGB {
    init(linear: (Double, Double, Double)) {
        func encode(_ value: Double) -> UInt8 {
            let v = min(max(value, 0), 1)
            return UInt8(((v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055) * 255).rounded())
        }
        self.init(encode(linear.0), encode(linear.1), encode(linear.2))
    }

    var linear: (Double, Double, Double) {
        func decode(_ value: UInt8) -> Double {
            let v = Double(value) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return (decode(red), decode(green), decode(blue))
    }

    /// Relative luminance as WCAG defines it.
    var luminance: Double {
        let (red, green, blue) = linear
        return 0.2126 * red + 0.7152 * green + 0.0722 * blue
    }

    /// WCAG contrast, 1...21.
    func contrast(with other: RGB) -> Double {
        let (dark, bright) = (min(luminance, other.luminance), max(luminance, other.luminance))
        return (bright + 0.05) / (dark + 0.05)
    }

    /// How strongly the LEDs shine, whatever the hue: 0...1.
    var strength: Double { Double(max(red, green, blue)) / 255 }

    /// The same hue with the LEDs at full power. Black stays black.
    var atFullPower: RGB {
        guard strength > 0 else { return self }
        func scale(_ value: UInt8) -> UInt8 { UInt8(min((Double(value) / strength).rounded(), 255)) }
        return RGB(scale(red), scale(green), scale(blue))
    }
}
