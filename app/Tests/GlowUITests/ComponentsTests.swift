// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import Foundation
import GlowCore
import SwiftUI
import Testing
@testable import GlowUI

@Suite struct ThemeTests {
    /// Every hue at several saturations and strengths, the extremes included.
    static let lights: [RGB] = stride(from: 0.0, to: 1, by: 1.0 / 24).flatMap { hue in
        [0, 0.3, 0.7, 1].flatMap { saturation in
            [0, 0.02, 0.05, 0.1, 0.3, 1].map { HueTone(hue: hue, saturation: saturation, brightness: $0).rgb }
        }
    }

    @Test func accentIsReadableForAnyLight() {
        for light in Self.lights {
            let accent = Theme.controlColor(for: light)
            #expect(accent.contrast(with: Theme.panelRGB) >= 3, "\(light.hex) gives \(accent.hex)")
            #expect(accent.contrast(with: Theme.raisedRGB) >= 3, "\(light.hex) gives \(accent.hex)")
            #expect(accent.contrast(with: Theme.inkRGB) >= 4.5, "\(light.hex) gives \(accent.hex)")
        }
    }

    @Test func readableColoursStayExactlyTheSame() {
        for hex in ["FF1E0A", "FFA04D", "00FFD0", "FFFFFF"] {
            #expect(Theme.controlColor(for: RGB(hex: hex)!).hex == hex)
        }
    }

    @Test func dimLightKeepsItsHue() {
        let dim = RGB(hex: "FF1E0A")!.scaled(by: 0.4)
        let accent = Theme.controlColor(for: dim)
        #expect(accent.red > 240 && accent.green < 60 && accent.blue < 40)
    }

    @Test func blueStaysBlueWhenItIsMadeLighter() {
        let tone = HueTone(Theme.controlColor(for: RGB(0, 0, 255)))
        #expect(abs(tone.hue - 2.0 / 3) < 0.05)
    }

    @Test func accentFallsBackToTheLitHalf() {
        let theme = Theme(light: LightFrame(top: .black, bottom: RGB(255, 160, 77)))
        #expect(theme.accentRGB == RGB(255, 160, 77))
    }

    @Test func textIsReadableOnEverySurface() {
        for surface in [Theme.wellRGB, Theme.roomRGB, Theme.panelRGB, Theme.raisedRGB, Theme.raisedHoverRGB] {
            #expect(Theme.textPrimaryRGB.contrast(with: surface) >= 7)
            #expect(Theme.textSecondaryRGB.contrast(with: surface) >= 4.5)
        }
        #expect(Theme.textFaintRGB.contrast(with: Theme.panelRGB) >= 4.5)
    }
}

@Suite struct SlowLightTests {
    private let red = LightFrame(top: RGB(255, 0, 0), bottom: RGB(255, 0, 0))

    @Test func blinkingDoesNotFlicker() {
        var slow = SlowLight(red)
        var strengths: [Double] = []
        for step in 0..<200 {
            slow.follow(step / 5 % 2 == 0 ? red : .off, for: 0.1)
            if step > 50 { strengths.append(slow.frame.top.strength) }
        }
        #expect(strengths.max()! - strengths.min()! < 0.3)
        #expect(strengths.min()! > 0.6)
        #expect(slow.frame.top.green == 0, "Dark moments must not change the hue")
    }

    @Test func arrivesAtANewColour() {
        var slow = SlowLight(red)
        let blue = LightFrame(top: RGB(0, 0, 255), bottom: RGB(0, 0, 255))
        for _ in 0..<100 { slow.follow(blue, for: 0.1) }
        #expect(slow.frame.top.blue > 250 && slow.frame.top.red < 12)
    }

    @Test func fadesWhenTheLightGoesOut() {
        var slow = SlowLight(red)
        for _ in 0..<150 { slow.follow(.off, for: 0.1) }
        #expect(slow.frame.top.strength < 0.01)
    }
}

@Suite struct HueToneTests {
    @Test func survivesTheRoundTrip() {
        for hex in ["FF1E0A", "0038FF", "00FF9C", "BFD7FF", "7F7F7F", "000000", "FFFFFF", "CD00FF", "010203"] {
            #expect(HueTone(RGB(hex: hex)!).rgb.hex == hex)
        }
    }

    @Test func remembersWhatGreyAndBlackCannotTell() {
        let blue = HueTone(hue: 0.6, saturation: 0.8, brightness: 1)
        #expect(HueTone(RGB(128, 128, 128), near: blue).hue == 0.6)
        let black = HueTone(.black, near: blue)
        #expect(black.hue == 0.6 && black.saturation == 0.8 && black.brightness == 0)
    }
}

@Suite struct MeterTests {
    @Test func peakStaysThenFalls() {
        var needle = MeterNeedle()
        for step in 0...10 { needle.move(to: 0.9, at: Double(step) / 30) }
        #expect(needle.reading.level > 0.85)
        for step in 11...40 { needle.move(to: 0, at: Double(step) / 30) }
        #expect(needle.reading.level < 0.05)
        #expect(needle.reading.peak > 0.85)
        for step in 41...160 { needle.move(to: 0, at: Double(step) / 30) }
        #expect(needle.reading.peak < 0.05)
    }

    @Test func strangeLevelsAreHarmless() {
        var needle = MeterNeedle()
        for (step, level) in [Double.nan, -4, 7, .infinity].enumerated() { needle.move(to: level, at: Double(step)) }
        #expect((0...1).contains(needle.reading.level))
    }
}

@Suite struct StageLayoutTests {
    @Test(arguments: [CGSize(width: 344, height: 580), CGSize(width: 380, height: 640), CGSize(width: 520, height: 900), CGSize(width: 1000, height: 700)])
    func micFitsAndEveryPartCanBeHit(size: CGSize) {
        let layout = StageLayout(size: size, topInset: 70, bottomInset: 92)
        #expect(layout.point(0, 0).y >= 69 && layout.point(0, MicShape.height).y <= size.height - 91)
        #expect(layout.point(-MicShape.baseRadius, 0).x > 0)
        #expect(layout.part(at: layout.point(0, 5)) == .sensor)
        #expect(layout.part(at: layout.point(0, 90)) == .top)
        #expect(layout.part(at: layout.point(0, 200)) == .bottom)
        #expect(layout.part(at: layout.point(0, 480)) == .dial)
        #expect(layout.part(at: CGPoint(x: 8, y: 200)) == nil)
    }
}

@Suite struct ComponentTextTests {
    @Test(arguments: ["en", "ru"])
    func everyTextIsTranslated(language: String) throws {
        let path = try #require(Bundle.module(for: language))
        for key in ComponentText.allCases {
            let text = path.localizedString(forKey: key.rawValue, value: "MISSING", table: "Components")
            #expect(text != "MISSING", "\(key.rawValue) in \(language)")
            #expect(!text.contains(where: { "·•∙‧⋅—–".contains($0) }), "\(key.rawValue) in \(language)")
        }
    }
}

private extension Bundle {
    static func module(for language: String) -> Bundle? {
        Words.resourceBundle.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:))
    }
}

@Test func dimmedLightLooksOnScreenAsOnTheMic() {
    let full = LightFrame(top: RGB(255, 100, 0), bottom: RGB(0, 0, 255))
    #expect(full.onScreen == full)
    #expect(LightFrame.off.onScreen == .off)
    // A quarter of the LED light looks about half as bright, not a quarter.
    #expect(LightFrame(top: RGB(64, 0, 0), bottom: RGB(0, 64, 32)).onScreen == LightFrame(top: RGB(128, 0, 0), bottom: RGB(0, 128, 64)))
}
