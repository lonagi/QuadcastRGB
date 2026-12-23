// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// The empty room: a wall, a desk, and enough grain to keep dark gradients free of bands.
struct StageRoom: View, Equatable {
    var layout: StageLayout

    var body: some View {
        Canvas { context, size in
            let edge = layout.point(0, MicShape.deskEdge).y
            context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: edge)), with: .linearGradient(
                Gradient(colors: [MicHardware.grey(0.052), MicHardware.grey(0.09)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: edge)
            ))
            context.fill(Path(CGRect(x: 0, y: edge, width: size.width, height: size.height - edge)), with: .linearGradient(
                Gradient(stops: [
                    .init(color: MicHardware.grey(0.112), location: 0), .init(color: MicHardware.grey(0.085), location: 0.3), .init(color: MicHardware.grey(0.05), location: 1),
                ]),
                startPoint: CGPoint(x: 0, y: edge), endPoint: CGPoint(x: 0, y: size.height)
            ))
            // The edge of the desk is a little out of focus.
            context.fill(Path(CGRect(x: 0, y: edge - 5, width: size.width, height: 6)), with: .linearGradient(
                Gradient(colors: [.black.opacity(0), .black.opacity(0.4)]), startPoint: CGPoint(x: 0, y: edge - 5), endPoint: CGPoint(x: 0, y: edge + 1)
            ))
            context.fill(Path(CGRect(x: 0, y: edge, width: size.width, height: 1)), with: .color(.white.opacity(0.05)))
        }
    }
}

/// Towards the controls the room sinks into the dark, so the lit wall does not end at a line.
struct RoomEdge: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Theme.room.opacity(0), location: 0), .init(color: Theme.room.opacity(0.2), location: 0.35),
                .init(color: Theme.room.opacity(0.72), location: 0.72), .init(color: Theme.room, location: 1),
            ],
            startPoint: .leading, endPoint: .trailing
        )
        .frame(width: 96)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// The mic without its light.
struct StageHardware: View {
    var layer: StageArt.Layer
    var layout: StageLayout

    var body: some View {
        let rect = layout.rect(layer.rect)
        Image(decorative: layer.image, scale: 1).resizable()
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
    }
}

extension StageArt {
    /// Light on the wall and on the desk, for behind the mic.
    func roomLight(in layout: StageLayout) -> [LitMaps.Map] {
        [map(room.bottom, layout) { $0.bottom }, map(room.top, layout) { $0.top }]
    }

    /// Light from the grille and on the mic itself, for in front of it.
    func micLight(in layout: StageLayout) -> [LitMaps.Map] {
        [
            map(mic.bottom, layout) { $0.bottom }, map(mic.top, layout) { $0.top },
            map(core.bottom, layout) { $0.bottom.overexposed }, map(core.top, layout) { $0.top.overexposed },
        ]
    }

    private func map(_ layer: Layer, _ layout: StageLayout, color: @escaping (LightFrame) -> RGB) -> LitMaps.Map {
        LitMaps.Map(image: layer.image, rect: layout.rect(layer.rect), color: color)
    }
}

private extension RGB {
    /// How a camera sees the LED itself: too much light, clipped, so orange burns out towards yellow and blue towards cyan.
    var overexposed: RGB {
        func burn(_ value: UInt8) -> UInt8 { UInt8(min(Double(value) * 1.5, Double(max(red, green, blue)))) }
        let peak = max(red, green, blue)
        return RGB(burn(red), burn(green), burn(blue)).mixed(with: RGB(peak, peak, peak), 0.12)
    }
}

/// Fine noise, one repeat of it. Only opaque enough to hide the steps between neighbouring dark tones.
enum Grain {
    static let image: Image = {
        let side = 256
        var seed: UInt64 = 0x2545_F491_4F6C_DD1D
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for index in 0..<side * side {
            seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
            let value = UInt8(seed >> 32 & 0x03)
            for channel in 0..<3 { pixels[index * 4 + channel] = value }
            pixels[index * 4 + 3] = value
        }
        guard
            let data = CGDataProvider(data: Data(pixels) as CFData),
            let image = CGImage(
                width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data,
                decode: nil, shouldInterpolate: false, intent: .defaultIntent
            )
        else { preconditionFailure("The buffer has the size the image asks for") }
        return Image(decorative: image, scale: 2)
    }()
}

/// Keeps the bitmaps while the size is about the same, and redraws them once a resize has settled.
@MainActor
@Observable
final class StageArtStore {
    @ObservationIgnored private var pending: Task<Void, Never>?
    private var current: StageArt?
    /// The last drawing made, so that a view that comes back does not draw it again.
    private static var shared: StageArt?

    func art(for pixelsPerUnit: CGFloat) -> StageArt {
        // Steps, so that small changes of the window reuse what is there.
        let wanted = max((pixelsPerUnit * 8).rounded(.up) / 8, 0.5)
        if let current {
            if current.pixelsPerUnit != wanted { redraw(at: wanted) }
            return current
        }
        if let shared = Self.shared, shared.pixelsPerUnit == wanted { return shared }
        let art = StageArt(pixelsPerUnit: wanted)
        Self.shared = art
        return art
    }

    func adopt() {
        if current == nil { current = Self.shared }
    }

    private func redraw(at pixelsPerUnit: CGFloat) {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, current?.pixelsPerUnit != pixelsPerUnit else { return }
            let art = StageArt(pixelsPerUnit: pixelsPerUnit)
            Self.shared = art
            current = art
        }
    }
}
