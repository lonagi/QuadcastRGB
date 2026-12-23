// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import GlowCore
import SwiftUI

/// Live input level with peak hold and a scale. `level` is read once per drawn frame, 0...1.
///
/// The three zones differ in height as well as in colour, and are named under the bar.
public struct LevelMeter: View {
    private let level: @Sendable () -> Double
    private let isActive: Bool
    private let showsScale: Bool

    /// Levels at which speech sounds right. Use it for the verdict too, so the words and the picture agree.
    public nonisolated static let goodRange: ClosedRange<Double> = 0.5...0.85

    @Environment(\.theme) private var theme

    public init(level: @escaping @Sendable () -> Double, isActive: Bool, showsScale: Bool = true) {
        self.level = level
        self.isActive = isActive
        self.showsScale = showsScale
    }

    public var body: some View {
        VStack(spacing: 6) {
            MeterFace(level: level, isActive: isActive, accent: theme.accentRGB).frame(height: MeterFace.height)
            if showsScale { MeterScale().opacity(isActive ? 1 : 0.5).accessibilityHidden(true) }
        }
    }
}

struct MeterReading: Equatable {
    var level: Double
    var peak: Double
    static let silent = MeterReading(level: 0, peak: 0)
}

/// Ballistics: jumps up with the voice, falls smoothly, the peak stays for a moment.
struct MeterNeedle {
    private(set) var reading = MeterReading.silent
    private var peakAge: TimeInterval = 0
    private var last: TimeInterval?

    mutating func move(to target: Double, at time: TimeInterval) {
        let seconds = min(max(time - (last ?? time), 0), 0.25)
        last = time
        let target = target.isFinite ? min(max(target, 0), 1) : 0
        let rise = 1 - exp(-seconds / 0.03), fall = 1 - exp(-seconds / 0.18)
        reading.level += (target - reading.level) * (target > reading.level ? rise : fall)
        if reading.level >= reading.peak {
            reading.peak = reading.level
            peakAge = 0
        } else {
            peakAge += seconds
            if peakAge > 1.2 { reading.peak = max(reading.level, reading.peak - seconds * 0.6) }
        }
    }
}

/// The picture of the meter: a row of lamps, short for quiet, taller for good, tallest for loud.
struct MeterFace: NSViewRepresentable {
    nonisolated static let height: CGFloat = 28

    var level: @Sendable () -> Double
    var isActive: Bool
    var accent: RGB

    func makeNSView(context: Context) -> MeterView { MeterView() }

    func updateNSView(_ view: MeterView, context: Context) {
        view.level = level
        view.accent = accent
        view.isMoving = isActive
        view.refresh()
    }
}

final class MeterView: LightView {
    var level: (@Sendable () -> Double)?
    var accent = RGB.black { didSet { if accent != oldValue { needsLayout = true } } }

    private static let step: CGFloat = 7
    private var lamps: [CALayer] = []
    private var needle = MeterNeedle()

    override func layout() {
        super.layout()
        let count = max(Int(bounds.width / Self.step), 1), step = bounds.width / CGFloat(count)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        layer?.sublayers?.forEach { $0.removeFromSuperlayer() }
        lamps = (0..<count).map { index in
            let zone = MeterZone(at: (Double(index) + 0.5) / Double(count))
            let socket = CALayer(), lamp = CALayer()
            socket.frame = CGRect(x: CGFloat(index) * step, y: bounds.height - zone.height, width: step - 2.5, height: zone.height)
            socket.backgroundColor = CGColor(gray: 1, alpha: 0.1)
            lamp.frame = socket.bounds
            lamp.backgroundColor = zone.color(accent: accent).cgColor
            for part in [socket, lamp] { part.cornerRadius = 1.5 }
            lamp.opacity = 0
            socket.addSublayer(lamp)
            layer?.addSublayer(socket)
            return lamp
        }
        show(needle.reading)
    }

    override func show(at time: TimeInterval) {
        if isMoving {
            needle.move(to: level?() ?? 0, at: time)
        } else {
            needle = MeterNeedle()
        }
        show(needle.reading)
    }

    // Answered at the moment VoiceOver asks: SwiftUI would keep the value of the last redraw.
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .levelIndicator }
    override func accessibilityLabel() -> String? { ComponentText.meter.text }
    override func accessibilityValue() -> Any? { needle.reading.level }
    override func accessibilityValueDescription() -> String? {
        guard isMoving else { return ComponentText.meterIdle.text }
        let level = needle.reading.level
        return "\(MeterZone(at: level).name.text), \(Int((level * 100).rounded()))%"
    }

    func show(_ reading: MeterReading) {
        let count = Double(lamps.count)
        let peak = reading.peak > 0.01 ? min(Int(reading.peak * count), lamps.count - 1) : nil
        for (index, lamp) in lamps.enumerated() {
            let light = index == peak ? 1 : Float(min(max(reading.level * count - Double(index), 0), 1))
            if lamp.opacity != light { lamp.opacity = light }
        }
    }
}

enum MeterZone {
    case quiet, good, loud

    init(at level: Double) {
        self = level < LevelMeter.goodRange.lowerBound ? .quiet : level > LevelMeter.goodRange.upperBound ? .loud : .good
    }

    var height: CGFloat {
        switch self {
        case .quiet: 10
        case .good: 18
        case .loud: MeterFace.height
        }
    }

    var name: ComponentText {
        switch self {
        case .quiet: .meterQuiet
        case .good: .meterGood
        case .loud: .meterLoud
        }
    }

    func color(accent: RGB) -> RGB {
        switch self {
        case .quiet: Theme.textFaintRGB
        case .good: accent
        case .loud: Theme.textPrimaryRGB
        }
    }
}

private struct MeterScale: View {
    var body: some View {
        GeometryReader { geometry in
            let good = LevelMeter.goodRange
            label(.quiet, from: 0, to: good.lowerBound, in: geometry.size.width)
            label(.good, from: good.lowerBound, to: good.upperBound, in: geometry.size.width)
            label(.loud, from: good.upperBound, to: 1, in: geometry.size.width, alignment: .trailing)
        }
        .frame(height: 14)
    }

    private func label(_ zone: MeterZone, from start: Double, to end: Double, in width: CGFloat, alignment: Alignment = .leading) -> some View {
        Text(verbatim: zone.name.text)
            .font(.system(size: 11))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize()
            .frame(width: (end - start) * width, alignment: alignment)
            .offset(x: start * width)
    }
}
