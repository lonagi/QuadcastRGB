// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// All scenes in a row, each showing its own light.
struct SceneStrip: View {
    var model: AppModel
    @Binding var isRenaming: Bool

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(model.library.scenes) { scene in
                        SceneTile(scene: scene, isSelected: scene.id == model.library.selectedID) { model.select(scene) }
                            .contextMenu { SceneActions(model: model, scene: scene, isRenaming: $isRenaming) }
                            .id(scene.id)
                    }
                }
                // Room for the focus ring.
                .padding(.vertical, 5)
            }
            .contentMargins(.horizontal, MainView.margin, for: .scrollContent)
            .scrollIndicators(.never)
            .mask { edgeFades }
            // Scenes run through the margins of the window and fade there, so it is clear that there are more.
            .padding(.horizontal, -MainView.margin)
            .padding(.vertical, -5)
            .onChange(of: model.library.selectedID) { withAnimation { scroller.scrollTo(model.library.selectedID, anchor: .center) } }
            .onAppear { scroller.scrollTo(model.library.selectedID, anchor: .center) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(.ui("scenes.title")))
    }

    private var edgeFades: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: MainView.margin - 4)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: MainView.margin - 4)
        }
    }
}

struct SceneTile: View {
    var scene: LightScene
    var isSelected: Bool
    var select: () -> Void

    static let width: CGFloat = 94
    static let pictureHeight: CGFloat = 40

    var body: some View {
        Button(action: select) {
            VStack(spacing: 6) {
                ScenePreview(scene: scene).frame(height: Self.pictureHeight)
                Text(verbatim: scene.localizedName).font(.system(size: 11)).lineLimit(1).truncationMode(.tail)
            }
            .padding(6)
            .frame(width: Self.width)
        }
        .buttonStyle(.glowTile(isSelected: isSelected))
        .help(scene.localizedName)
    }
}
