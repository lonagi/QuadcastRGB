// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// Scenes and the editor of the chosen one.
struct LightTab: View {
    @Bindable var model: AppModel
    @State private var isRenaming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            LightProblemNotice(model: model)
            ReactionNotice(model: model)
            HStack(spacing: 8) {
                SceneTitle(model: model, isRenaming: $isRenaming)
                saveButton
                Spacer(minLength: 12)
                GlowSwitch(.ui("light.power"), isOn: $model.settings.lightIsOn).fixedSize()
            }
            SceneStrip(model: model, isRenaming: $isRenaming)
            GlowPanel {
                StyleEditor(scene: $model.currentScene, zone: $model.zone, memory: $model.styleMemory, model: model)
            }
        }
        .confirmationDialog(
            Text(.ui("scene.delete.title \(model.sceneToDelete?.localizedName ?? "")")),
            isPresented: Binding { model.sceneToDelete != nil } set: { if !$0 { model.sceneToDelete = nil } }
        ) {
            Button(role: .destructive) { model.confirmDeletion() } label: { Text(.ui("scene.delete")) }
            Button(role: .cancel) {} label: { Text(.ui("scene.delete.cancel")) }
        } message: {
            Text(.ui("scene.delete.detail"))
        }
    }

    private var saveButton: some View {
        Button {
            model.library.duplicate(model.library.selectedID)
            Task { isRenaming = true }
        } label: {
            Label { Text(.ui("scene.saveAsNew")) } icon: { Image(systemName: "plus") }
        }
        .buttonStyle(.glowQuiet)
        .fixedSize()
        .help(Text(.ui("scene.saveAsNew.help")))
    }
}

/// Why the mic does not show the scene that is being edited.
private struct ReactionNotice: View {
    var model: AppModel

    var body: some View {
        if model.problem == nil {
            switch model.decision.reason {
            case .muted: Notice(title: .ui("reaction.muted.title"), text: .ui("reaction.muted")) { EmptyView() }
            case .onAir: Notice(title: .ui("reaction.onAir.title"), text: .ui("reaction.onAir")) { EmptyView() }
            case .scene, .switchedOff, .screenAsleep: EmptyView()
            }
        }
    }
}

/// The name of the scene, which turns into a text field, and everything that can be done with the scene.
private struct SceneTitle: View {
    var model: AppModel
    @Binding var isRenaming: Bool
    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        let scene = model.currentScene
        HStack(spacing: 6) {
            if isRenaming {
                TextField(text: $draft, prompt: Text(verbatim: scene.localizedName)) { Text(.ui("scene.name")) }
                    .textFieldStyle(.plain)
                    .focused($isFocused)
                    .padding(.horizontal, 8)
                    .frame(width: 240, height: 30)
                    .background {
                        RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).fill(Theme.well)
                        RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).strokeBorder(Theme.textSecondary, lineWidth: 1)
                    }
                    .onSubmit { finish(saving: true) }
                    .onExitCommand { finish(saving: false) }
                    .onChange(of: isFocused) { if !isFocused { finish(saving: true) } }
                    .onAppear {
                        draft = scene.localizedName
                        isFocused = true
                    }
            } else {
                Text(verbatim: scene.localizedName).lineLimit(1).accessibilityAddTraits(.isHeader)
                SceneMenu(model: model, scene: scene, isRenaming: $isRenaming)
            }
        }
        .font(.system(size: 18, weight: .semibold))
        .fontWidth(.expanded)
        .foregroundStyle(Theme.textPrimary)
        .frame(height: 30)
        .onChange(of: scene.id) { isRenaming = false }
    }

    private func finish(saving: Bool) {
        guard isRenaming else { return }
        if saving { model.library.rename(model.currentScene.id, to: draft) }
        isRenaming = false
    }
}

/// The button with three dots next to the scene name.
private struct SceneMenu: View {
    var model: AppModel
    var scene: LightScene
    @Binding var isRenaming: Bool

    var body: some View {
        Menu {
            SceneActions(model: model, scene: scene, isRenaming: $isRenaming)
        } label: {
            Label { Text(.ui("scene.actions")) } icon: { Image(systemName: "ellipsis") }
        }
        .menuStyle(.button)
        .buttonStyle(.glowIcon)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(Text(.ui("scene.actions")))
    }
}

/// What can be done with a scene, for its menu and for a right click on it.
struct SceneActions: View {
    var model: AppModel
    var scene: LightScene
    @Binding var isRenaming: Bool

    var body: some View {
        Button { startRenaming(scene.id) } label: { Text(.ui("scene.rename")) }
        Button {
            if let copy = model.library.duplicate(scene.id) { startRenaming(copy.id) }
        } label: { Text(.ui("scene.duplicate")) }
        if model.library.isChangedBuiltIn(scene.id) {
            Button { model.library.restoreOriginal(scene.id) } label: { Text(.ui("scene.restore")) }
        }
        Divider()
        Button(role: .destructive) { model.delete(scene) } label: { Text(.ui("scene.delete")) }
            .disabled(!model.library.canDelete)
        if model.library.hasMissingBuiltIns {
            Button { model.library.bringBackBuiltIns() } label: { Text(.ui("scene.bringBack")) }
        }
    }

    private func startRenaming(_ id: UUID) {
        model.library.select(id)
        // The title closes its text field when the scene changes, so open it one turn later.
        Task { isRenaming = true }
    }
}
