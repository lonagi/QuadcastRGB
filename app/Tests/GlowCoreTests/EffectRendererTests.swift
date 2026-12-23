// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import Testing
@testable import GlowCore

struct EffectRendererTests {
    private static let palette = [RGB(255, 40, 0), RGB(0, 255, 80), RGB(40, 0, 255)]
    private static let white = [RGB(255, 255, 255)]
    /// Half a year without a restart.
    private static let longUptime = 15_811_200.0

    private func color(
        _ effect: EffectKind, _ colors: [RGB] = palette, speed: Double = 0.5, zone: Zone = .top, at time: Double, voice: Double = 0
    ) -> RGB {
        EffectRenderer.color(of: ZoneStyle(effect: effect, colors: colors, speed: speed), zone: zone, at: time, voiceLevel: voice)
    }

    private func distance(_ a: RGB, _ b: RGB) -> Int {
        max(abs(Int(a.red) - Int(b.red)), abs(Int(a.green) - Int(b.green)), abs(Int(a.blue) - Int(b.blue)))
    }

    // MARK: Solid and brightness

    @Test func solidIsExactlyTheChosenColor() {
        for value in stride(from: 0, through: 255, by: 5) {
            let chosen = RGB(UInt8(value), UInt8(255 - value), UInt8(value / 2))
            #expect(color(.solid, [chosen], at: 12.3) == chosen)
        }
    }

    @Test func brightnessLooksEven() {
        var scene = LightScene(name: "", top: ZoneStyle(effect: .solid, colors: [RGB(200, 100, 0)]))
        #expect(EffectRenderer.frame(for: scene, at: 0).top == RGB(200, 100, 0))
        scene.brightness = 0.5
        #expect(EffectRenderer.frame(for: scene, at: 0) == LightFrame(top: RGB(50, 25, 0), bottom: RGB(50, 25, 0)))
        scene.brightness = 0
        #expect(EffectRenderer.frame(for: scene, at: 0) == .off)
    }

    @Test func zonesUseTheirOwnStyle() {
        let scene = LightScene(
            name: "", top: ZoneStyle(effect: .solid, colors: [RGB(1, 2, 3)]), bottom: ZoneStyle(effect: .solid, colors: [RGB(4, 5, 6)])
        )
        #expect(EffectRenderer.frame(for: scene, at: 0) == LightFrame(top: RGB(1, 2, 3), bottom: RGB(4, 5, 6)))
    }

    // MARK: All effects

    /// A light of one colour can get darker but never brighter or another colour.
    @Test(arguments: EffectKind.allCases, Zone.allCases)
    func staysWithinItsColor(effect: EffectKind, zone: Zone) {
        let only = RGB(250, 120, 10)
        for step in 0..<4000 {
            let shown = color(effect, [only], zone: zone, at: Double(step) * 0.0173, voice: Double(step % 100) / 99)
            #expect(shown.red <= only.red && shown.green <= only.green && shown.blue <= only.blue)
            #expect(shown.red >= shown.green && shown.green >= shown.blue)
        }
    }

    @Test(arguments: EffectKind.allCases)
    func survivesOddInput(effect: EffectKind) {
        let odd = [Double.nan, .infinity, -.infinity, .greatestFiniteMagnitude, -1e300, -3, 0, 0.3, 7, 1e18]
        for value in odd {
            _ = color(effect, speed: value, at: 5)
            _ = color(effect, at: value)
            _ = color(effect, at: 5, voice: value)
            let scene = LightScene(name: "", top: ZoneStyle(effect: effect, colors: Self.palette), brightness: value)
            _ = EffectRenderer.frame(for: scene, at: value, voiceLevel: value)
        }
        #expect(color(effect, speed: .nan, at: 5) == color(effect, speed: 0.5, at: 5))
        #expect(color(effect, speed: 40, at: 5) == color(effect, speed: 1, at: 5))
        #expect(color(effect, speed: -1, at: 5) == color(effect, speed: 0, at: 5))

        var empty = ZoneStyle(effect: effect, colors: Self.palette)
        empty.colors = []
        #expect(EffectRenderer.color(of: empty, zone: .top, at: 5) == .black)
    }

    @Test(arguments: EffectKind.allCases)
    func colorsBeyondTheLimitAreIgnored(effect: EffectKind) {
        let many = (0..<14).map { RGB(UInt8($0 * 18), UInt8(255 - $0 * 18), 128) }
        let allowed = Array(many.prefix(effect.colorRange.upperBound))
        for step in 0..<50 {
            let time = Double(step) * 0.37
            #expect(color(effect, many, at: time, voice: 0.8) == color(effect, allowed, at: time, voice: 0.8))
        }
    }

    @Test(arguments: EffectKind.allCases)
    func dependsOnlyOnItsInput(effect: EffectKind) {
        let times = (0..<200).map { Self.longUptime + Double($0) * 0.11 }
        let forward = times.map { color(effect, at: $0) }
        let backward = times.reversed().map { color(effect, at: $0) }
        #expect(forward == backward.reversed())
    }

    /// The step from one millisecond to the next, at top speed, after half a year and right after a restart.
    @Test(arguments: [EffectKind.solid, .breathe, .cycle, .wave, .candle, .aurora], [0, longUptime])
    func movesWithoutJumps(effect: EffectKind, start: Double) {
        for zone in Zone.allCases {
            for speed in [0, 0.5, 1] {
                var last = color(effect, speed: speed, zone: zone, at: start)
                var biggest = 0
                for step in 1...20_000 {
                    let next = color(effect, speed: speed, zone: zone, at: start + Double(step) * 0.001)
                    biggest = max(biggest, distance(last, next))
                    last = next
                }
                #expect(biggest <= 4, "\(effect) \(zone) at speed \(speed)")
            }
        }
    }

    /// A loop that has run millions of times looks exactly like the first one.
    @Test(arguments: [(EffectKind.breathe, 9.0, 1.6), (.blink, 3, 0.4), (.cycle, 7, 0.5), (.wave, 5, 0.35)])
    func keepsItsPrecision(effect: EffectKind, slow: Double, fast: Double) {
        for (speed, period) in [(0.0, slow), (1, fast)] {
            let loop = period * Double(Self.palette.count)
            let start = (Self.longUptime / loop).rounded() * loop
            for step in 0..<500 {
                let offset = 0.0031 + loop * Double(step) / 500
                #expect(distance(color(effect, speed: speed, at: offset), color(effect, speed: speed, at: start + offset)) <= 1)
            }
        }
    }

    /// More than three flashes in one second can trigger photosensitive epilepsy (WCAG 2.3.1).
    @Test(arguments: EffectKind.allCases.filter { $0 != .voice }, Zone.allCases)
    func neverFlashesMoreThanThreeTimesASecond(effect: EffectKind, zone: Zone) {
        // The hardest contrast each effect can be given.
        let colors = effect == .cycle || effect == .wave || effect == .aurora ? Self.white + [.black] : Self.white
        var flashes: [Double] = []
        var (low, high, isRising) = (1.0, 0.0, false)
        for step in 0..<120_000 {
            let time = Double(step) * 0.005
            let light = Double(color(effect, colors, speed: 1, zone: zone, at: time).green) / 255
            low = min(low, light)
            high = max(high, light)
            if !isRising, light > low + 0.1 {
                (isRising, high) = (true, light)
                flashes.append(time)
            } else if isRising, light < high - 0.1 {
                (isRising, low) = (false, light)
            }
        }
        let most = flashes.indices.map { first in flashes[first...].prefix { $0 < flashes[first] + 1 }.count }.max() ?? 0
        #expect(most <= 3)
    }

    @Test(arguments: [EffectKind.breathe, .blink, .cycle, .wave, .candle, .aurora, .lightning])
    func higherSpeedMovesMore(effect: EffectKind) {
        func movement(_ speed: Double) -> Int {
            (1...6000).reduce(0) { $0 + distance(color(effect, speed: speed, at: Double($1 - 1) * 0.05), color(effect, speed: speed, at: Double($1) * 0.05)) }
        }
        #expect(movement(0) < movement(0.5))
        #expect(movement(0.5) < movement(1))
    }

    // MARK: Each effect

    @Test func breatheReachesFullLightAndNeverGoesOut() {
        let shown = (0..<4000).map { color(.breathe, Self.white, at: Double($0) * 0.005).green }
        #expect(shown.max() == 255)
        #expect(shown.min()! > 0)
        #expect(shown.min()! < 10)
    }

    @Test func breatheShowsEveryColorInTurn() {
        let period = 9.0
        for (index, expected) in Self.palette.enumerated() {
            #expect(color(.breathe, speed: 0, at: (Double(index) + 0.42) * period) == expected)
        }
    }

    @Test func blinkIsOnAndOffForTheSameTime() {
        let shown = (0..<3000).map { color(.blink, Self.white, speed: 0, at: Double($0) * 0.003).green }
        let on = shown.count { $0 > 128 }
        #expect(shown.contains(255) && shown.contains(0))
        #expect((1400...1600).contains(on))
    }

    @Test func cycleKeepsBothZonesTogetherAndStopsAtEveryColor() {
        for (index, expected) in Self.palette.enumerated() {
            #expect(color(.cycle, speed: 0, at: Double(index) * 7) == expected)
        }
        for step in 0..<100 {
            #expect(color(.cycle, zone: .top, at: Double(step) * 0.3) == color(.cycle, zone: .bottom, at: Double(step) * 0.3))
        }
    }

    @Test func waveReachesTheBottomLater() {
        let period = 5.0
        for step in 0..<100 {
            let time = 40 + Double(step) * 0.21
            #expect(distance(color(.wave, speed: 0, zone: .bottom, at: time + 0.7 * period), color(.wave, speed: 0, zone: .top, at: time)) <= 1)
        }
    }

    @Test func mixingKeepsItsLight() {
        let middle = Light(RGB(255, 0, 0)).mixed(with: Light(RGB(0, 255, 0)), 0.5).rgb
        #expect(Int(middle.red) + Int(middle.green) > 220, "no dark dip between two bright colours")
        let grey = Light(.black).mixed(with: Light(RGB(255, 255, 255)), 0.5).rgb
        #expect(grey.green < 64, "half way to white looks half as bright, so it is far less than half the light")
        #expect(distance(grey, RGB(grey.green, grey.green, grey.green)) <= 1)
        #expect(Light(RGB(9, 8, 7)).mixed(with: Light(RGB(1, 2, 3)), 0).rgb == RGB(9, 8, 7))
        #expect(Light(RGB(9, 8, 7)).mixed(with: Light(RGB(1, 2, 3)), 1).rgb == RGB(1, 2, 3))
    }

    @Test func lightningStrikesFastAndFadesSlowlyAtIrregularTimes() {
        let step = 0.005
        let shown = (0..<120_000).map { Double(color(.lightning, Self.white, at: Double($0) * step).green) / 255 }
        var strikes: [Int] = []
        for index in 20..<shown.count - 200 where shown[index] > 0.35 && shown[index - 12] < 0.1 {
            if let last = strikes.last, index - last < 200 { continue }
            strikes.append(index)
        }
        #expect(strikes.count > 60)
        for strike in strikes {
            let peak = strike + (0..<20).max { shown[strike + $0] < shown[strike + $1] }!
            #expect(Double(peak - strike) * step < 0.08)
            let glow = shown[(peak + Int(0.25 / step))]
            #expect(glow > 0.06 && glow < shown[peak], "still glowing a quarter of a second later")
        }
        let gaps = zip(strikes.dropFirst(), strikes).map { Double($0 - $1) * step }
        #expect(gaps.max()! > 2 * gaps.min()!)
        #expect(Set(gaps.map { ($0 * 10).rounded() }).count > 15)
    }

    @Test func candleFlickersAroundABrightFlameAndSometimesDips() {
        let shown = (0..<30_000).map { Double(color(.candle, Self.white, at: Double($0) * 0.02).green) / 255 }
        let average = shown.reduce(0, +) / Double(shown.count)
        #expect((0.45...0.85).contains(average))
        let dips = shown.count { $0 < 0.3 }
        #expect(dips > 0 && dips < shown.count / 10)
        #expect(shown.min()! > 0.03, "the flame never goes out")
    }

    /// Correlation of the two zones' green channel: 1 means they move together.
    private func togetherness(_ effect: EffectKind) -> Double {
        let samples = (0..<20_000).map { step in
            (Double(color(effect, zone: .top, at: Double(step) * 0.05).green), Double(color(effect, zone: .bottom, at: Double(step) * 0.05).green))
        }
        let count = Double(samples.count)
        let (a, b) = (samples.reduce(0) { $0 + $1.0 } / count, samples.reduce(0) { $0 + $1.1 } / count)
        let together = samples.reduce(0) { $0 + ($1.0 - a) * ($1.1 - b) }
        let (spreadA, spreadB) = (samples.reduce(0) { $0 + pow($1.0 - a, 2) }, samples.reduce(0) { $0 + pow($1.1 - b, 2) })
        return together / (spreadA * spreadB).squareRoot()
    }

    @Test func auroraZonesDriftApart() { #expect(abs(togetherness(.aurora)) < 0.3) }

    @Test func candleZonesAreOneFlameButNotACopy() {
        let together = togetherness(.candle)
        #expect(together > 0.4 && together < 0.95)
    }

    @Test func voiceGoesFromTheFirstColorToTheLast() {
        let levels = LightScene.builtIn.last!.top.colors
        for zone in Zone.allCases {
            #expect(color(.voice, levels, zone: zone, at: 3, voice: 0) == levels.first)
            #expect(color(.voice, levels, zone: zone, at: 3, voice: 0.02) == levels.first, "room noise is silence")
            #expect(color(.voice, levels, zone: zone, at: 3, voice: 1) == levels.last)
            var last = levels[0]
            for step in 0...1000 {
                let next = color(.voice, levels, zone: zone, at: 3, voice: Double(step) / 1000)
                #expect(distance(last, next) <= 6)
                last = next
            }
        }
        let ramp = [RGB.black, RGB(255, 255, 255)]
        #expect(color(.voice, ramp, zone: .bottom, at: 0, voice: 0.4).green > color(.voice, ramp, zone: .top, at: 0, voice: 0.4).green)
    }
}
