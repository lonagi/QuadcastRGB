// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import SwiftUI

/// Slider lit by the mic, 0...1. `format` turns the value into the number shown and spoken.
///
/// Drag anywhere on it, hold Option to move ten times finer, use the arrow keys (Shift for big steps).
/// With a `defaultValue` a notch marks it and a double click goes back to it.
public struct GlowSlider: View {
    private let title: LocalizedStringResource
    @Binding private var value: Double
    private let format: (Double) -> String
    private let defaultValue: Double?
    private let accent: Color?

    @Environment(\.isEnabled) private var isEnabled
    @FocusState private var isFocused: Bool
    @State private var keys = ArrowKeyFocus()
    @State private var isHovered = false
    @State private var drag: DragStart?
    @State private var lastPress: (time: Date, location: CGPoint)?

    private struct DragStart { var value: Double; var location: CGFloat; var isFine: Bool }

    public init(
        _ title: LocalizedStringResource, value: Binding<Double>,
        format: @escaping (Double) -> String = { "\(Int(($0 * 100).rounded()))%" },
        defaultValue: Double? = nil, accent: Color? = nil
    ) {
        self.title = title
        _value = value
        self.format = format
        self.defaultValue = defaultValue
        self.accent = accent
    }

    public var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 13)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                Spacer(minLength: 8)
                ValueText(format(clamped))
            }
            GeometryReader { geometry in
                SliderFace(value: clamped, mark: defaultValue, accent: accent, phase: phase)
                    .contentShape(Rectangle())
                    .gesture(dragging(width: geometry.size.width))
            }
            .frame(height: SliderFace.height)
        }
        .opacity(isEnabled ? 1 : 0.42)
        .onHover { isHovered = $0 }
        .arrowKeys(isFocused: $isFocused, state: $keys, isEnabled: isEnabled) { x, y in set(value + x + y) }
        .accessibilityRepresentation {
            Slider(value: Binding(get: { clamped }, set: { set($0) }), in: 0...1, step: 0.05) { Text(title) }
                .accessibilityValue(Text(verbatim: format(clamped)))
        }
    }

    private var clamped: Double { value.isFinite ? min(max(value, 0), 1) : 0 }

    private var phase: ControlPhase {
        guard isEnabled else { return .disabled }
        var phase: ControlPhase = []
        if isHovered { phase.insert(.hovered) }
        if drag != nil { phase.insert(.pressed) }
        if keys.showsRing { phase.insert(.focused) }
        return phase
    }

    private func set(_ new: Double) {
        let new = min(max(new, 0), 1)
        if new != value { value = new }
    }

    private func dragging(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { gesture in
                let travel = max(width - SliderFace.thumb.width, 1)
                let isFine = NSEvent.modifierFlags.contains(.option)
                guard let start = drag else {
                    keys = ArrowKeyFocus(isPointerDown: true)
                    isFocused = true
                    if let defaultValue, isSecondPress(gesture) {
                        set(defaultValue)
                    } else if abs(gesture.startLocation.x - (SliderFace.thumb.width / 2 + clamped * travel)) > SliderFace.thumb.width {
                        set((gesture.startLocation.x - SliderFace.thumb.width / 2) / travel)
                    }
                    drag = DragStart(value: clamped, location: gesture.location.x, isFine: isFine)
                    return
                }
                if start.isFine != isFine {
                    drag = DragStart(value: clamped, location: gesture.location.x, isFine: isFine)
                } else {
                    set(start.value + (gesture.location.x - start.location) / travel * (isFine ? 0.1 : 1))
                }
            }
            .onEnded { _ in
                drag = nil
                keys.isPointerDown = false
            }
    }

    /// Counted here because the event that is current in AppKit need not be the click, and then it has no click count.
    private func isSecondPress(_ gesture: DragGesture.Value) -> Bool {
        defer { lastPress = (gesture.time, gesture.startLocation) }
        guard let lastPress else { return false }
        return gesture.time.timeIntervalSince(lastPress.time) < NSEvent.doubleClickInterval
            && abs(gesture.startLocation.x - lastPress.location.x) < 5 && abs(gesture.startLocation.y - lastPress.location.y) < 5
    }
}

/// The picture of the slider: a fader cap in a groove that fills with light.
struct SliderFace: View {
    var value: Double
    var mark: Double?
    var accent: Color?
    var phase: ControlPhase = []
    /// Replaces the light in the groove, for example with a brightness ramp.
    var groove: LinearGradient?

    static let height: CGFloat = 26
    static let thumb = CGSize(width: 12, height: 22)

    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { geometry in
            let travel = geometry.size.width - Self.thumb.width
            let position = Self.thumb.width / 2 + value * travel
            ZStack(alignment: .leading) {
                if let mark {
                    Capsule().fill(Theme.textFaint)
                        .frame(width: 1.5, height: 14)
                        .offset(x: Self.thumb.width / 2 + mark * travel - 0.75)
                }
                track(filledTo: position)
                cap.offset(x: position - Self.thumb.width / 2)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: Self.height)
    }

    private func track(filledTo position: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Theme.well)
            if let groove {
                Capsule().fill(groove)
            } else {
                Capsule()
                    .fill(LinearGradient(colors: [light.opacity(0.4), light], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(position, 5))
            }
            Capsule().strokeBorder(Theme.hairline, lineWidth: 1)
        }
        .frame(height: 5)
    }

    private var light: Color { accent ?? theme.accent }

    private var cap: some View {
        let shape = RoundedRectangle(cornerRadius: 3.5, style: .continuous)
        let isActive = phase.contains(.hovered) || phase.contains(.pressed)
        return shape
            .fill(LinearGradient(
                colors: isActive ? [Color(white: 0.44), Color(white: 0.27)] : [Color(white: 0.36), Color(white: 0.2)],
                startPoint: .top, endPoint: .bottom
            ))
            .overlay { shape.strokeBorder(.white.opacity(0.16), lineWidth: 1) }
            .overlay { Capsule().fill(light).frame(width: 2, height: phase.contains(.pressed) ? 16 : 12) }
            .background { shape.stroke(.black.opacity(0.55), lineWidth: 3) }
            .focusRing(phase.contains(.focused), radius: 3)
            .frame(width: Self.thumb.width, height: Self.thumb.height)
    }
}
