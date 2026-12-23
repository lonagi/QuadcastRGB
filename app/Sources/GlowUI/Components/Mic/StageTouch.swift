// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import GlowCore
import SwiftUI

/// Pointer handling for the drawing: click a half, tap the sensor, turn the dial by dragging or scrolling.
/// Only the mic itself takes clicks, so the window can still be moved by the room around it.
struct StageTouch: View {
    var layout: StageLayout
    @Binding var hovered: StageLayout.Part?
    var gain: Double?
    var selectedZone: Zone?
    var onSelectZone: (Zone) -> Void
    var onToggleMute: () -> Void
    var onGainChange: (Double) -> Void

    @State private var press: Press?
    @State private var scrollMonitor = ScrollMonitor()

    private struct Press {
        var part: StageLayout.Part
        var gain: Double
    }

    /// Points of travel from the lowest to the highest gain.
    private static let fullTurn: CGFloat = 220

    var body: some View {
        Color.clear
            .contentShape(outline)
            .gesture(DragGesture(minimumDistance: 0).onChanged(changed).onEnded(ended))
            .onContinuousHover { phase in
                switch phase {
                case .active(let location): point(at: press?.part ?? available(layout.part(at: location)))
                case .ended: if press == nil { point(at: nil) }
                }
            }
            .onChange(of: gain, initial: true) { scrollMonitor.gain = gain }
            .onChange(of: hovered == .dial) { _, isOverDial in
                if isOverDial { scrollMonitor.start(onGainChange) } else { scrollMonitor.stop() }
            }
            .onDisappear {
                scrollMonitor.stop()
                point(at: nil)
            }
            .accessibilityHidden(true)
    }

    private var outline: Path {
        var path = Path()
        for part in StageLayout.Part.allCases where available(part) != nil { path.addPath(StageLayout.outline(of: part)) }
        return path.applying(layout.transform)
    }

    private func available(_ part: StageLayout.Part?) -> StageLayout.Part? {
        switch part {
        case .dial: gain == nil ? nil : part
        case .top, .bottom: selectedZone == nil ? nil : part
        case .sensor, nil: part
        }
    }

    private func point(at part: StageLayout.Part?) {
        guard part != hovered else { return }
        hovered = part
        switch part {
        case .dial: NSCursor.resizeLeftRight.set()
        case .sensor, .top, .bottom: NSCursor.pointingHand.set()
        case nil: NSCursor.arrow.set()
        }
    }

    private func changed(_ drag: DragGesture.Value) {
        guard let press else {
            guard let part = available(layout.part(at: drag.startLocation)) else { return }
            press = Press(part: part, gain: gain ?? 0)
            return
        }
        guard press.part == .dial else { return }
        turn(to: press.gain + (drag.translation.width - drag.translation.height) / Self.fullTurn)
    }

    private func ended(_ drag: DragGesture.Value) {
        defer { press = nil }
        guard let press, press.part == layout.part(at: drag.location) else { return }
        switch press.part {
        case .sensor: onToggleMute()
        case .top: onSelectZone(.top)
        case .bottom: onSelectZone(.bottom)
        case .dial: break
        }
    }

    private func turn(to value: Double) {
        let value = min(max(value, 0), 1)
        if value != gain { onGainChange(value) }
    }
}

/// Scroll wheel events while the pointer is over the dial. SwiftUI has no gesture for them.
@MainActor
final class ScrollMonitor {
    /// Counted on here too: several events may come before the view is drawn again.
    var gain: Double?
    private var token: Any?

    func start(_ onGainChange: @escaping (Double) -> Void) {
        guard token == nil else { return }
        token = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            // The glide after the fingers have left must not go on changing the gain.
            guard let self, let gain, event.momentumPhase.isEmpty else { return nil }
            let up = event.isDirectionInvertedFromDevice ? -event.scrollingDeltaY : event.scrollingDeltaY
            let new = min(max(gain + (event.hasPreciseScrollingDeltas ? up / 400 : up * 0.02), 0), 1)
            if new != gain {
                self.gain = new
                onGainChange(new)
            }
            return nil
        }
    }

    func stop() {
        if let token { NSEvent.removeMonitor(token) }
        token = nil
    }
}

/// The same parts for VoiceOver and Voice Control.
struct StageVoiceOver: View {
    var layout: StageLayout
    var isMuted: Bool
    var gain: Double?
    var gainText: (Double) -> String
    var selectedZone: Zone?
    var onSelectZone: (Zone) -> Void
    var onToggleMute: () -> Void
    var onGainChange: (Double) -> Void

    var body: some View {
        ZStack {
            element(.sensor, label: isMuted ? .sensorUnmute : .sensorMute)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, onToggleMute)
            if let selectedZone {
                ForEach(Zone.allCases, id: \.self) { zone in
                    element(zone == .top ? .top : .bottom, label: zone == .top ? .zoneTopEdit : .zoneBottomEdit)
                        .accessibilityAddTraits(selectedZone == zone ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { onSelectZone(zone) }
                }
            }
            if let gain {
                place(over: .dial) {
                    Color.clear.accessibilityRepresentation {
                        Slider(value: Binding(get: { gain }, set: { onGainChange($0) }), in: 0...1, step: 0.05) { Text(verbatim: ComponentText.gain.text) }
                            .accessibilityValue(Text(verbatim: gainText(gain)))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func element(_ part: StageLayout.Part, label: ComponentText) -> some View {
        place(over: part) {
            Color.clear.accessibilityElement().accessibilityLabel(Text(verbatim: label.text))
        }
    }

    private func place(over part: StageLayout.Part, @ViewBuilder content: () -> some View) -> some View {
        let rect = layout.rect(StageLayout.outline(of: part).boundingRect)
        return content().frame(width: rect.width, height: rect.height).position(x: rect.midX, y: rect.midY)
    }
}
