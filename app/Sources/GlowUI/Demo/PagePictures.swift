// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// The pictures of the GitHub page that are not screenshots, drawn with the same mic as in the app.
enum PagePictures {
    static let coverSize = CGSize(width: 1280, height: 640)
    static let statesSize = CGSize(width: 1280, height: 560)
    static let downloadSize = CGSize(width: 380, height: 76)

    /// Also fits the preview that GitHub shows when somebody shares the link: 2 to 1, nothing important near the edges.
    struct Cover: View {
        private let lights: [LightFrame] = [
            .still("FF1E0A"), .still("FF7A1A"), .still("FFC21F"), .still("00E67A"),
            .still("00B3FF"), .still("2A4BFF"), LightFrame(top: RGB(hex: "FF2D8A")!, bottom: RGB(hex: "7A2BFF")!),
        ]

        var body: some View {
            ZStack(alignment: .top) {
                LineUp(lights: lights, micHeight: 392, bottom: 26, spacing: 172)
                VStack(spacing: 10) {
                    Text(verbatim: "QuadCast Light")
                        .font(.system(size: 88, weight: .bold)).fontWidth(.expanded).tracking(-1.5)
                        .foregroundStyle(Theme.textPrimary)
                    Text(.ui("page.cover"))
                        .font(.system(size: 27, weight: .medium))
                        .foregroundStyle(Theme.textPrimary.opacity(0.78))
                }
                .padding(.top, 44)
            }
            .pageFrame()
        }
    }

    /// What the reactions do, without words about settings.
    struct States: View {
        var body: some View {
            HStack(spacing: 16) {
                panel(.ui("page.state.scene"), .ui("page.state.scene.detail"), light: .still("00B3FF"))
                panel(.ui("page.state.onAir"), .ui("page.state.onAir.detail"), light: frame(of: Reactions.standard.onAir.scene))
                panel(.ui("page.state.muted"), .ui("page.state.muted.detail"), light: frame(of: Reactions.standard.muted.scene))
            }
        }

        private func frame(of scene: LightScene) -> LightFrame { EffectRenderer.frame(for: scene, at: 0) }

        private func panel(_ title: String, _ detail: String, light: LightFrame) -> some View {
            ZStack(alignment: .bottom) {
                LineUp(lights: [light], micHeight: 400, bottom: 124, spacing: 0)
                VStack(spacing: 6) {
                    Text(verbatim: title).font(.system(size: 26, weight: .bold)).fontWidth(.expanded).foregroundStyle(Theme.textPrimary)
                    Text(verbatim: detail).font(.system(size: 20)).foregroundStyle(Theme.textPrimary.opacity(0.75))
                }
                .padding(.bottom, 26)
            }
            .pageFrame()
        }
    }

    struct Download: View {
        var body: some View {
            HStack(spacing: 14) {
                Image(systemName: "arrow.down.to.line").font(.system(size: 25, weight: .bold))
                Text(.ui("page.download")).font(.system(size: 26, weight: .bold)).fontWidth(.expanded)
            }
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme(light: .still("FF5A1F")).accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// Mics next to each other in one room.
private struct LineUp: View {
    var lights: [LightFrame]
    var micHeight: CGFloat
    /// From the lower edge of the picture to the foot of the mics.
    var bottom: CGFloat
    var spacing: CGFloat

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let room = layout(at: 0, in: size)
            let art = StageArt(pixelsPerUnit: room.scale * displayScale)
            ZStack {
                StageRoom(layout: room)
                // The glow of all mics adds up on the wall, so each one gives less.
                LitMaps(maps: all(in: size, dimmed: lights.count > 1 ? 0.45 : 0) { art.roomLight(in: $0) }, frame: { _ in .off }, isAnimated: false)
                Grain.image.resizable(resizingMode: .tile).opacity(0.8)
                ForEach(lights.indices, id: \.self) { index in
                    let layout = layout(at: index, in: size)
                    ZStack {
                        StageHardware(layer: art.hardware, layout: layout)
                        MicDial(gain: 0.75, isHovered: false, mark: Theme.textPrimary, layout: layout)
                    }
                }
                LitMaps(maps: all(in: size, dimmed: 0) { art.micLight(in: $0) }, frame: { _ in .off }, isAnimated: false)
            }
        }
    }

    private func layout(at index: Int, in size: CGSize) -> StageLayout {
        let shift = (CGFloat(index) - CGFloat(lights.count - 1) / 2) * spacing
        return StageLayout(size: size, scale: micHeight / MicShape.height, foot: CGPoint(x: size.width / 2 + shift, y: size.height - bottom))
    }

    /// Every mic keeps its own light, whatever the shared layer is asked for.
    private func all(in size: CGSize, dimmed: Double, _ maps: (StageLayout) -> [LitMaps.Map]) -> [LitMaps.Map] {
        lights.enumerated().flatMap { index, light in
            maps(layout(at: index, in: size)).map { map in
                LitMaps.Map(image: map.image, rect: map.rect) { _ in map.color(light.onScreen).mixed(with: .black, dimmed) }
            }
        }
    }
}

private extension LightFrame {
    static func still(_ hex: String) -> LightFrame {
        let color = RGB(hex: hex) ?? .black
        return LightFrame(top: color, bottom: color)
    }
}

private extension View {
    func pageFrame() -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return clipShape(shape).overlay { shape.strokeBorder(.white.opacity(0.1), lineWidth: 1) }
    }
}
