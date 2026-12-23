// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import GlowCore
import SwiftUI

// The light changes thirty times a second, all day long. Only colours change, so nothing is drawn again:
// plain layers get a new colour and the window server does the rest. This takes a fraction of the
// processor time that a SwiftUI timeline needs.

/// Asks its views for a new frame while any of them moves.
@MainActor
final class LightTicker {
    static let shared = LightTicker()
    static let framesPerSecond = 30.0

    private let views = NSHashTable<LightView>.weakObjects()
    private var timer: Timer?
    private var count = 0

    func add(_ view: LightView) {
        views.add(view)
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1 / Self.framesPerSecond, repeats: true) { _ in
            MainActor.assumeIsolated { LightTicker.shared.tick() }
        }
        timer.tolerance = 0.004
        // Also while a slider is dragged or a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func remove(_ view: LightView) {
        views.remove(view)
        if views.allObjects.isEmpty { stop() }
    }

    private func tick() {
        let moving = views.allObjects
        guard !moving.isEmpty else { return stop() }
        count += 1
        let now = LightClock.now
        for view in moving where count.isMultiple(of: view.ticksPerFrame) { view.refresh(at: now) }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }
}

/// A view that shows the light of the moment. Moves only while its window can be seen.
@MainActor
class LightView: NSView {
    /// 1 is every tick, 2 every second one.
    var ticksPerFrame: Int { 1 }
    var isMoving = false { didSet { if isMoving != oldValue { startOrStop() } } }

    /// Sets the colours of the layers. Runs without implicit animations.
    func show(at time: TimeInterval) {}

    final func refresh(at time: TimeInterval = LightClock.now) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        show(at: time)
        CATransaction.commit()
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Made in code only") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        if let window {
            NotificationCenter.default.addObserver(
                self, selector: #selector(startOrStop), name: NSWindow.didChangeOcclusionStateNotification, object: window
            )
        }
        startOrStop()
    }

    @objc private func startOrStop() {
        if isMoving, window?.occlusionState.contains(.visible) == true {
            LightTicker.shared.add(self)
        } else {
            LightTicker.shared.remove(self)
        }
    }
}

/// Light maps, each a mask over a layer filled with the colour of its zone.
struct LitMaps: NSViewRepresentable {
    struct Map {
        var image: CGImage
        var rect: CGRect
        var color: (LightFrame) -> RGB
    }

    var maps: [Map]
    var frame: (TimeInterval) -> LightFrame
    var isAnimated: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> LitMapsView { LitMapsView() }

    func updateNSView(_ view: LitMapsView, context: Context) {
        view.source = frame
        view.isCalm = reduceMotion && isAnimated
        view.maps = maps
        view.isMoving = isAnimated
        view.refresh()
    }
}

final class LitMapsView: LightView {
    var source: ((TimeInterval) -> LightFrame)?
    /// With Reduce Motion the light only drifts.
    var isCalm = false { didSet { if isCalm != oldValue { slow = nil } } }
    private var slow: (light: SlowLight, time: TimeInterval)?

    var maps: [LitMaps.Map] = [] {
        didSet {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            defer { CATransaction.commit() }
            while lamps.count > maps.count { lamps.removeLast().removeFromSuperlayer() }
            while lamps.count < maps.count {
                let lamp = CALayer()
                lamp.mask = CALayer()
                layer?.addSublayer(lamp)
                lamps.append(lamp)
            }
            for (lamp, map) in zip(lamps, maps) {
                lamp.frame = map.rect
                lamp.mask?.frame = lamp.bounds
                lamp.mask?.contents = map.image
            }
        }
    }
    private var lamps: [CALayer] = []

    override func show(at time: TimeInterval) {
        guard var light = source?(time) else { return }
        if isCalm {
            var next = slow ?? (SlowLight(light), time)
            next.light.follow(light, for: min(max(time - next.time, 0), 1))
            next.time = time
            slow = next
            light = next.light.frame
        }
        for (lamp, map) in zip(lamps, maps) {
            // Dim light is full light with less opacity: it must not darken what it falls on.
            let color = map.color(light)
            lamp.backgroundColor = color.atFullPower.cgColor
            lamp.opacity = Float(color.strength)
        }
    }
}

extension RGB {
    var cgColor: CGColor { CGColor(srgbRed: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255, alpha: 1) }
}
