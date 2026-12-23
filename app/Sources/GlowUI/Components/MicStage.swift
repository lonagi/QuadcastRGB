// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import GlowCore
import SwiftUI

/// The room with the mic in it: live preview and direct controls in one.
///
/// Fills the space it gets. The mic stands between `topInset` (window buttons) and `bottomInset`
/// (device name and status, laid over the desk by the caller).
public struct MicStage: View {
    /// Colours for a moment of `LightClock`. Called once per drawn frame.
    private let frame: (TimeInterval) -> LightFrame
    /// false: the light stands still, so nothing needs to redraw.
    private let isAnimated: Bool
    private let isConnected: Bool
    private let isMuted: Bool
    /// 0...1, nil hides the dial interaction.
    private let gain: Double?
    /// nil while both zones show the same light: there is nothing to choose then.
    private let selectedZone: Zone?
    private let onSelectZone: (Zone) -> Void
    private let onToggleMute: () -> Void
    private let onGainChange: (Double) -> Void
    /// The number shown and spoken for the gain. Give the same one as for the gain slider.
    private let gainText: (Double) -> String
    private let topInset: CGFloat
    private let bottomInset: CGFloat

    @Environment(\.displayScale) private var displayScale
    @State private var store = StageArtStore()
    @State private var hovered: StageLayout.Part?

    public init(
        frame: @escaping (TimeInterval) -> LightFrame, isAnimated: Bool, isConnected: Bool, isMuted: Bool, gain: Double?,
        selectedZone: Zone?, onSelectZone: @escaping (Zone) -> Void, onToggleMute: @escaping () -> Void, onGainChange: @escaping (Double) -> Void,
        gainText: @escaping (Double) -> String = { "\(Int(($0 * 100).rounded()))%" }, topInset: CGFloat = 70, bottomInset: CGFloat = 92
    ) {
        self.frame = frame
        self.isAnimated = isAnimated
        self.isConnected = isConnected
        self.isMuted = isMuted
        self.gain = gain
        self.selectedZone = selectedZone
        self.onSelectZone = onSelectZone
        self.onToggleMute = onToggleMute
        self.onGainChange = onGainChange
        self.gainText = gainText
        self.topInset = topInset
        self.bottomInset = bottomInset
    }

    public var body: some View {
        GeometryReader { geometry in
            // A window may measure its views once before it has a size.
            if geometry.size.width > 1, geometry.size.height > 1 {
                stage(in: StageLayout(size: geometry.size, topInset: topInset, bottomInset: bottomInset))
            }
        }
        .background(Theme.room)
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: ComponentText.stage.text))
    }

    private func stage(in layout: StageLayout) -> some View {
        let art = store.art(for: layout.scale * displayScale)
        return ZStack {
            StageRoom(layout: layout).equatable()
            LitMaps(maps: art.roomLight(in: layout), frame: visibleFrame, isAnimated: isAnimated && isConnected)
            Grain.image.resizable(resizingMode: .tile).opacity(0.8)
            RoomEdge()
            ZStack {
                StageHardware(layer: isConnected ? art.hardware : art.hardwareUnplugged, layout: layout)
                MicDial(gain: isConnected ? gain : nil, isHovered: hovered == .dial, mark: Theme.textPrimary, layout: layout)
            }
            // As one picture, or the stand would shine through the dial.
            .compositingGroup()
            .opacity(isConnected ? 1 : 0.7)
            LitMaps(maps: art.micLight(in: layout), frame: visibleFrame, isAnimated: isAnimated && isConnected)
            StageNotes(
                layout: layout, hovered: isConnected ? hovered : nil, selectedZone: isConnected ? selectedZone : nil,
                isMuted: isConnected && isMuted, gain: gain.map(gainText)
            )
            if isConnected {
                StageTouch(
                    layout: layout, hovered: $hovered, gain: gain, selectedZone: selectedZone,
                    onSelectZone: onSelectZone, onToggleMute: onToggleMute, onGainChange: onGainChange
                )
                StageVoiceOver(
                    layout: layout, isMuted: isMuted, gain: gain, gainText: gainText, selectedZone: selectedZone,
                    onSelectZone: onSelectZone, onToggleMute: onToggleMute, onGainChange: onGainChange
                )
            }
        }
        .onAppear { store.adopt() }
    }

    private var visibleFrame: (TimeInterval) -> LightFrame { isConnected ? { frame($0).onScreen } : { _ in .off } }
}
