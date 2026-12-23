// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import GlowCore
import SwiftUI

/// A close-up of the grille showing the two zones of a scene, really animated by EffectRenderer.
/// Only a picture: no click handling, no label. It fills the frame it gets.
public struct LightSwatch: View {
    private let scene: LightScene
    private let isAnimated: Bool
    private let cornerRadius: CGFloat
    private let voiceLevel: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `voiceLevel` feeds the voice effect. Without it the swatch shows a made-up voice.
    public init(scene: LightScene, isAnimated: Bool = true, cornerRadius: CGFloat = 7, voiceLevel: Double? = nil) {
        self.scene = scene
        self.isAnimated = isAnimated
        self.cornerRadius = cornerRadius
        self.voiceLevel = voiceLevel
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            SwatchLight(scene: scene, voiceLevel: voiceLevel, isAnimated: isAnimated && scene.isAnimated && !reduceMotion)
            Image(decorative: GrilleTile.image, scale: GrilleTile.scale).resizable(resizingMode: .tile)
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.1), lineWidth: 1) }
        .accessibilityHidden(true)
    }
}

private struct SwatchLight: NSViewRepresentable {
    var scene: LightScene
    var voiceLevel: Double?
    var isAnimated: Bool

    func makeNSView(context: Context) -> SwatchLightView { SwatchLightView() }

    func updateNSView(_ view: SwatchLightView, context: Context) {
        view.scene = scene
        view.voiceLevel = voiceLevel
        view.isMoving = isAnimated
        view.refresh()
    }
}

private final class SwatchLightView: LightView {
    var scene: LightScene?
    var voiceLevel: Double?

    override var ticksPerFrame: Int { 2 }
    override func makeBackingLayer() -> CALayer { CAGradientLayer() }

    override func show(at time: TimeInterval) {
        guard let scene, let gradient = layer as? CAGradientLayer else { return }
        let time = isMoving ? time : Self.stillMoment
        let light = EffectRenderer.frame(for: scene, at: time, voiceLevel: voiceLevel ?? Self.pretendVoice(at: time)).onScreen
        gradient.colors = [
            light.top.scaled(by: 0.72), light.top, light.top.mixed(with: light.bottom, 0.5), light.bottom, light.bottom.scaled(by: 0.72),
        ].map(\.cgColor)
        gradient.locations = [0, 0.3, 0.5, 0.7, 1]
    }

    /// A moment at which every effect shows something typical.
    private static let stillMoment: TimeInterval = 1.3

    private static func pretendVoice(at time: TimeInterval) -> Double {
        let phrase = max(0, sin(time * 1.1) * 0.5 + 0.5)
        return phrase * (0.55 + 0.3 * sin(time * 7.3) + 0.15 * sin(time * 12.7))
    }
}

/// One repeat of a perforated sheet: dark metal with see-through holes.
private enum GrilleTile {
    static let scale: CGFloat = 3
    private static let pitch: CGFloat = 4

    static let image: CGImage = {
        let size = CGSize(width: pitch, height: 7)
        guard let context = CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { preconditionFailure("A \(Int(size.width))x\(Int(size.height)) bitmap can always be made") }
        context.scaleBy(x: scale, y: scale)
        context.setFillColor(CGColor(srgbRed: 0.035, green: 0.03, blue: 0.027, alpha: 0.8))
        context.fill(CGRect(origin: .zero, size: size))
        context.setBlendMode(.clear)
        // A honeycomb like on the mic: corners at the top and at the bottom.
        let reach: CGFloat = 1.85
        for center in [CGPoint(x: 0, y: 0), CGPoint(x: pitch, y: 0), CGPoint(x: pitch / 2, y: 3.5), CGPoint(x: 0, y: 7), CGPoint(x: pitch, y: 7)] {
            context.addLines(between: (0..<6).map { corner in
                let turn = CGFloat(corner) * .pi / 3
                return CGPoint(x: center.x + reach * sin(turn), y: center.y + reach * cos(turn))
            })
            context.fillPath()
        }
        guard let image = context.makeImage() else { preconditionFailure("The bitmap was just made") }
        return image
    }()
}
