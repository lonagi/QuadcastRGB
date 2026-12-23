// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// Everything that makes up a light: halves, effect, colours, brightness and speed.
struct StyleEditor: View {
    @Binding var scene: LightScene
    @Binding var zone: Zone
    @Binding var memory: StyleMemory
    var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            halves
            EffectPicker(scene: scene, zone: editedZone, memory: memory) { memory.setEffect($0, in: &scene, zone: editedZone) }
            if style.effect.needsVoiceLevel {
                PermissionNotice(model: model, title: .ui("voice.permission.title"), reason: .ui("voice.permission"))
            }
            ColorRow(
                title: style.effect == .voice ? .ui("colors.voice") : .ui("colors.title"),
                colors: Binding { style.colors } set: { new in scene.editStyle(of: editedZone) { $0.colors = new } },
                range: style.effect.colorRange
            )
            HStack(alignment: .top, spacing: 24) {
                GlowSlider(.ui("light.brightness"), value: $scene.brightness)
                if hasSpeed {
                    GlowSlider(.ui("light.speed"), value: Binding { style.speed } set: { new in
                        scene.editStyle(of: editedZone) { $0.speed = new }
                    }, defaultValue: 0.5)
                }
            }
        }
    }

    private var halves: some View {
        HStack(spacing: 16) {
            GlowSwitch(.ui("zones.linked"), isOn: Binding { scene.zonesAreLinked } set: { memory.setLinked($0, in: &scene) })
                .fixedSize()
            Spacer(minLength: 0)
            if !scene.zonesAreLinked {
                ZoneTabs(zone: $zone).frame(width: 190)
            }
        }
        .frame(height: 30)
    }

    private var editedZone: Zone { scene.zonesAreLinked ? .top : zone }
    private var style: ZoneStyle { scene.style(for: editedZone) }
    private var hasSpeed: Bool { style.effect != .solid && style.effect != .voice }
}

private struct ZoneTabs: View {
    @Binding var zone: Zone
    @Environment(\.theme) private var theme

    var body: some View {
        GlowTabs(.ui("zones.title"), selection: $zone, options: [
            .init(.top, .ui("zones.top"), accent: theme.topAccent),
            .init(.bottom, .ui("zones.bottom"), accent: theme.bottomAccent),
        ], size: .small)
    }
}

/// Every effect as a tile that shows what the zone would look like with it.
private struct EffectPicker: View {
    var scene: LightScene
    var zone: Zone
    var memory: StyleMemory
    var pick: (EffectKind) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(EffectKind.allCases, id: \.self) { effect in
                Button { pick(effect) } label: {
                    HStack(spacing: 9) {
                        ScenePreview(scene: preview(of: effect), cornerRadius: 5).frame(width: 34, height: 26)
                        Text(effect.title).lineLimit(1).minimumScaleFactor(0.85)
                        Spacer(minLength: 0)
                    }
                    .padding(6)
                }
                .buttonStyle(.glowTile(isSelected: scene.style(for: zone).effect == effect))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(.ui("effects.title")))
    }

    private func preview(of effect: EffectKind) -> LightScene {
        LightScene(id: scene.id, name: "", top: memory.style(for: effect, in: scene, zone: zone))
    }
}
