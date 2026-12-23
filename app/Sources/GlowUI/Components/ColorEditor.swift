// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// Compact colour editor for a popover: hue and saturation field, brightness, hex, suggestions.
/// Every change goes out at once, so the mic follows the pointer.
public struct ColorEditor: View {
    @Binding private var color: RGB
    /// Kept apart from `color`: black and grey have no hue, but the pointer must stay where it was.
    @State private var tone: HueTone

    public static let width: CGFloat = 248

    public init(color: Binding<RGB>) {
        _color = color
        _tone = State(initialValue: HueTone(color.wrappedValue))
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HueField(tone: $tone)
                .frame(height: 132)
            BrightnessSlider(tone: $tone)
            HexField(color: Binding(get: { tone.rgb }, set: { tone = HueTone($0, near: tone) }))
            suggestions
        }
        .frame(width: Self.width)
        .padding(14)
        .background(Theme.panel)
        .onChange(of: tone) { if tone.rgb != color { color = tone.rgb } }
        .onChange(of: color) { if tone.rgb != color { tone = HueTone(color, near: tone) } }
    }

    private var suggestions: some View {
        HStack(spacing: 0) {
            ForEach(Suggestion.all, id: \.name) { suggestion in
                Button {
                    tone = HueTone(suggestion.color, near: tone)
                } label: {
                    Text(verbatim: suggestion.name.text)
                }
                .buttonStyle(SuggestionStyle(color: suggestion.color, isSelected: tone.rgb == suggestion.color))
                .accessibilityLabel(Text(verbatim: suggestion.name.text))
                .accessibilityAddTraits(tone.rgb == suggestion.color ? .isSelected : [])
                .help(suggestion.name.text)
                if suggestion.name != Suggestion.all.last?.name { Spacer(minLength: 0) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: ComponentText.colorSuggestions.text))
    }
}

/// Hue, saturation and brightness, each 0...1.
struct HueTone: Equatable {
    var hue: Double
    var saturation: Double
    var brightness: Double

    init(hue: Double, saturation: Double, brightness: Double) {
        self.hue = hue
        self.saturation = saturation
        self.brightness = brightness
    }

    /// What `color` cannot tell (the hue of grey, the saturation of black) is taken from `near`.
    init(_ color: RGB, near other: HueTone? = nil) {
        let red = Double(color.red) / 255, green = Double(color.green) / 255, blue = Double(color.blue) / 255
        let high = max(red, green, blue), range = high - min(red, green, blue)
        brightness = high
        saturation = high > 0 ? range / high : (other?.saturation ?? 0)
        guard range > 0 else {
            hue = other?.hue ?? 0
            return
        }
        let sector = high == red ? (green - blue) / range : high == green ? (blue - red) / range + 2 : (red - green) / range + 4
        hue = (sector / 6 + 1).truncatingRemainder(dividingBy: 1)
    }

    var rgb: RGB {
        func channel(_ offset: Double) -> UInt8 {
            let k = (offset + hue * 6).truncatingRemainder(dividingBy: 6)
            let value = brightness * (1 - saturation * max(0, min(k, 4 - k, 1)))
            return UInt8((min(max(value, 0), 1) * 255).rounded())
        }
        return RGB(channel(5), channel(3), channel(1))
    }

    var atFullBrightness: HueTone { HueTone(hue: hue, saturation: saturation, brightness: 1) }
}

private struct Suggestion {
    var name: ComponentText
    var color: RGB

    static let all = [
        Suggestion(name: .warmWhite, color: RGB(0xFF, 0xC9, 0x8A)),
        Suggestion(name: .amber, color: RGB(0xFF, 0x8A, 0x1F)),
        Suggestion(name: .red, color: RGB(0xFF, 0x1E, 0x0A)),
        Suggestion(name: .pink, color: RGB(0xFF, 0x2D, 0x8A)),
        Suggestion(name: .violet, color: RGB(0x8A, 0x3D, 0xFF)),
        Suggestion(name: .blue, color: RGB(0x00, 0x4D, 0xFF)),
        Suggestion(name: .cyan, color: RGB(0x00, 0xD5, 0xFF)),
        Suggestion(name: .green, color: RGB(0x00, 0xFF, 0x66)),
    ]
}

/// Hue from left to right, saturation from bottom to top.
private struct HueField: View {
    @Binding var tone: HueTone

    @FocusState private var isFocused: Bool
    @State private var keys = ArrowKeyFocus()

    private static let radius: CGFloat = 8

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                LinearGradient(colors: (0...12).map { HueTone(hue: Double($0) / 12, saturation: 1, brightness: 1).rgb.color }, startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom)
            }
            .clipShape(RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Self.radius, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1) }
            .overlay {
                Circle()
                    .fill(tone.atFullBrightness.rgb.color)
                    .strokeBorder(.white, lineWidth: 2.5)
                    .background { Circle().stroke(.black.opacity(0.5), lineWidth: 3) }
                    .frame(width: 20, height: 20)
                    .position(x: tone.hue * size.width, y: (1 - tone.saturation) * size.height)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                if !keys.isPointerDown { keys = ArrowKeyFocus(isPointerDown: true) }
                isFocused = true
                tone.hue = min(max(drag.location.x / size.width, 0), 0.9999)
                tone.saturation = 1 - min(max(drag.location.y / size.height, 0), 1)
                lightUpIfBlack()
            }.onEnded { _ in keys.isPointerDown = false })
        }
        .focusRing(keys.showsRing, radius: Self.radius)
        .arrowKeys(isFocused: $isFocused, state: $keys) { x, y in
            tone.hue = (tone.hue + x + 1).truncatingRemainder(dividingBy: 1)
            tone.saturation = min(max(tone.saturation + y, 0), 1)
            lightUpIfBlack()
        }
        .accessibilityRepresentation {
            VStack {
                Slider(value: $tone.hue, in: 0...0.9999, step: 1.0 / 36) { Text(verbatim: ComponentText.colorHue.text) }
                    .accessibilityValue(Text(verbatim: "\(Int((tone.hue * 360).rounded()))°"))
                Slider(value: $tone.saturation, in: 0...1, step: 0.05) { Text(verbatim: ComponentText.colorSaturation.text) }
                    .accessibilityValue(Text(verbatim: "\(Int((tone.saturation * 100).rounded()))%"))
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: ComponentText.colorField.text))
        }
    }

    /// Picking a hue while the colour is black would change nothing you can see.
    private func lightUpIfBlack() {
        if tone.brightness < 0.02 { tone.brightness = 1 }
    }
}

private struct BrightnessSlider: View {
    @Binding var tone: HueTone

    @FocusState private var isFocused: Bool
    @State private var keys = ArrowKeyFocus()
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sun.min").accessibilityHidden(true).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
            GeometryReader { geometry in
                SliderFace(value: tone.brightness, accent: tone.rgb.color, phase: phase, groove: ramp)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                        if !keys.isPointerDown { keys = ArrowKeyFocus(isPointerDown: true) }
                        isFocused = true
                        let travel = geometry.size.width - SliderFace.thumb.width
                        tone.brightness = min(max((drag.location.x - SliderFace.thumb.width / 2) / travel, 0), 1)
                    }.onEnded { _ in keys.isPointerDown = false })
            }
            .frame(height: SliderFace.height)
            ValueText("\(Int((tone.brightness * 100).rounded()))%").frame(width: 38, alignment: .trailing)
        }
        .onHover { isHovered = $0 }
        .arrowKeys(isFocused: $isFocused, state: $keys) { x, y in tone.brightness = min(max(tone.brightness + x + y, 0), 1) }
        .accessibilityRepresentation {
            Slider(value: $tone.brightness, in: 0...1, step: 0.05) { Text(verbatim: ComponentText.colorBrightness.text) }
                .accessibilityValue(Text(verbatim: "\(Int((tone.brightness * 100).rounded()))%"))
        }
    }

    private var phase: ControlPhase {
        var phase: ControlPhase = []
        if isHovered { phase.insert(.hovered) }
        if keys.showsRing { phase.insert(.focused) }
        return phase
    }

    private var ramp: LinearGradient {
        LinearGradient(colors: [.black, tone.atFullBrightness.rgb.color], startPoint: .leading, endPoint: .trailing)
    }
}

/// Takes what people paste: "#FF8800", "ff8800", "#f80", with spaces around.
private struct HexField: View {
    @Binding var color: RGB

    @State private var text = ""
    /// The text as the colour set it. Anything else was typed by the person.
    @State private var shown = ""
    @State private var isWrong = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(color.color)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
                    .frame(width: 28, height: 28)
                HStack(spacing: 2) {
                    Text(verbatim: "#").foregroundStyle(Theme.textFaint).accessibilityHidden(true)
                    TextField(text: $text, prompt: nil) { Text(verbatim: ComponentText.colorHex.text) }
                        .textFieldStyle(.plain)
                        .foregroundStyle(Theme.textPrimary)
                        .focused($isFocused)
                        .onSubmit(finish)
                        .accessibilityLabel(Text(verbatim: ComponentText.colorHex.text))
                }
                .font(.system(size: 13, design: .monospaced))
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background {
                    RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).fill(Theme.well)
                    RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                        .strokeBorder(isFocused ? Theme.textPrimary : Theme.hairline, lineWidth: isFocused ? 1.5 : 1)
                }
            }
            if isWrong {
                Text(verbatim: ComponentText.colorHexError.text).font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
            }
        }
        .onAppear { show(color) }
        .onChange(of: color) { if RGB(hex: text) != color { show(color) } }
        .onChange(of: text) { typed() }
        .onChange(of: isFocused) { if !isFocused { finish() } }
    }

    private func typed() {
        let digits = text.filter { !$0.isWhitespace && $0 != "#" }
        if digits != text {
            text = digits
            return
        }
        isWrong = digits.count > 6 || !digits.allSatisfy(\.isHexDigit)
        // Three digits are a full colour too, but may be the first half of six: wait for Return.
        if digits.count == 6, let typed = RGB(hex: digits) {
            shown = digits
            if typed != color { color = typed }
        }
    }

    /// Return, or the field loses the focus: often because another part of the editor was clicked,
    /// and then old text must not win over the new colour.
    private func finish() {
        guard text != shown else { return }
        let typed = RGB(hex: text)
        if let typed { color = typed }
        show(typed ?? color)
    }

    private func show(_ color: RGB) {
        text = color.hex
        shown = text
        isWrong = false
    }
}

private struct SuggestionStyle: ButtonStyle {
    var color: RGB
    var isSelected: Bool

    private var checkmark: Color {
        color.contrast(with: Theme.inkRGB) > color.contrast(with: Theme.textPrimaryRGB) ? Theme.ink : Theme.textPrimary
    }

    func makeBody(configuration: Configuration) -> some View {
        PhaseReader(isPressed: configuration.isPressed) { phase in
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(color.color)
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(.white.opacity(phase.contains(.hovered) ? 0.6 : 0.16), lineWidth: phase.contains(.hovered) ? 1.5 : 1)
                }
                .overlay {
                    if isSelected {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(checkmark)
                    }
                }
                .opacity(phase.contains(.pressed) ? 0.75 : 1)
                .frame(width: 24, height: 24)
                .focusRing(phase.contains(.focused), radius: 6)
        }
    }
}
