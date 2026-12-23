// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// What opens under the menu bar icon: the things needed in the middle of a call.
struct MenuBarView: View {
    @Bindable var model: AppModel
    var openApp: () -> Void
    var quit: () -> Void

    static let width: CGFloat = 316

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: model.micName)
                    .font(.system(size: 13, weight: .semibold))
                    .fontWidth(.expanded)
                    .foregroundStyle(Theme.textPrimary)
                Text(model.status).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)

            if model.sound.isPresent {
                MuteButton(model: model, isCompact: true)
                if model.listenersText != nil { ListenersRow(model: model) }
                if model.sound.gain != nil {
                    GlowSlider(.ui("sound.gain"), value: $model.gain, format: model.gainText)
                }
            }
            line
            GlowSwitch(.ui("light.power"), isOn: $model.settings.lightIsOn)
            GlowSlider(.ui("light.brightness"), value: $model.currentScene.brightness).disabled(!model.settings.lightIsOn)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(model.library.scenes) { scene in
                    let isSelected = scene.id == model.library.selectedID
                    Button { model.select(scene) } label: {
                        ScenePreview(scene: scene).frame(height: 30).padding(4)
                    }
                    .buttonStyle(.glowTile(isSelected: isSelected))
                    .help(scene.localizedName)
                    .accessibilityLabel(Text(verbatim: scene.localizedName))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            line
            HStack(spacing: 8) {
                Button(action: openApp) { Text(.ui("menu.open")) }.buttonStyle(.glowQuiet)
                Spacer(minLength: 0)
                Button(action: quit) { Text(.ui("menu.quit")) }.buttonStyle(.glowQuiet)
            }
        }
        .padding(16)
        .frame(width: Self.width)
        .background(Theme.room)
        .glowTheme(isAnimated: model.decision.scene?.isAnimated ?? false, scene: model.decision.scene?.id) { model.frame(at: $0) }
        .preferredColorScheme(.dark)
    }

    private var line: some View { Rectangle().fill(Theme.hairline).frame(height: 1) }
}

/// The icon in the menu bar: a small QuadCast that is filled when live, crossed out when muted and hollow without a mic.
struct MenuBarIcon: View {
    enum State { case live, muted, noMic }
    var state: State

    init(_ state: State) { self.state = state }

    var body: some View {
        Image(nsImage: Self.image(for: state)).accessibilityLabel(Text(label))
    }

    private var label: LocalizedStringResource {
        switch state {
        case .live: .ui("menu.icon.live")
        case .muted: .ui("menu.icon.muted")
        case .noMic: .ui("menu.icon.noMic")
        }
    }

    @MainActor static func image(for state: State) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            draw(state)
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func draw(_ state: State) {
        NSColor.black.set()
        let body = NSBezierPath(roundedRect: NSRect(x: 6, y: 3.5, width: 6, height: 13.5), xRadius: 1.8, yRadius: 1.8)
        if state == .noMic {
            body.lineWidth = 1.2
            body.stroke()
        } else {
            body.fill()
        }
        // The ring it hangs in, with a gap to the body, and the foot.
        NSGraphicsContext.current?.compositingOperation = .clear
        NSBezierPath(rect: NSRect(x: 3, y: 5.7, width: 12, height: 3.6)).fill()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
        NSBezierPath(roundedRect: NSRect(x: 3, y: 6.7, width: 12, height: 1.6), xRadius: 0.8, yRadius: 0.8).fill()
        NSBezierPath(roundedRect: NSRect(x: 4.5, y: 1, width: 9, height: 1.4), xRadius: 0.7, yRadius: 0.7).fill()
        NSBezierPath(rect: NSRect(x: 8.3, y: 2, width: 1.4, height: 2)).fill()
        guard state == .muted else { return }
        let slash = NSBezierPath()
        slash.lineCapStyle = .round
        slash.move(to: NSPoint(x: 3, y: 15.5))
        slash.line(to: NSPoint(x: 15, y: 3))
        NSGraphicsContext.current?.compositingOperation = .clear
        slash.lineWidth = 4
        slash.stroke()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
        slash.lineWidth = 1.5
        slash.stroke()
    }
}

extension AppModel {
    var menuBarIcon: MenuBarIcon.State {
        guard isConnected, link != .connecting || sound.isPresent else { return .noMic }
        return isMuted ? .muted : .live
    }
}
