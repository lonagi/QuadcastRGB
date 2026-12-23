// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import GlowCore
import SwiftUI

struct QuadCastLightApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    static let mainWindow = "main"

    var body: some Scene {
        @Bindable var model = delegate.model
        Window(Text(verbatim: "QuadCast Light"), id: Self.mainWindow) {
            MainView(model: model)
                .background(WindowReader { model.mainWindowChanged(isOpen: $0, isVisible: $1) })
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(MainView.idealSize)
        .commands { AppCommands(model: model) }

        Settings {
            SettingsView(model: model)
                .toolbarBackground(Theme.room, for: .windowToolbar)
                .toolbarBackground(.visible, for: .windowToolbar)
        }

        MenuBarExtra(isInserted: $model.settings.showsMenuBarIcon) {
            MenuBarContent(model: model)
        } label: {
            MenuBarIcon(model.menuBarIcon)
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarContent: View {
    var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        MenuBarView(model: model) {
            dismiss()
            model.prepareToShowWindow()
            openWindow(id: QuadCastLightApp.mainWindow)
            NSApp.activate(ignoringOtherApps: true)
        } quit: {
            NSApp.terminate(nil)
        }
    }
}

private struct AppCommands: Commands {
    @Bindable var model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button { showAbout() } label: { Text(.ui("menu.about")) }
        }
        CommandGroup(before: .toolbar) {
            ForEach(Array(MainTab.allCases.enumerated()), id: \.element) { index, tab in
                Button { model.tab = tab } label: { Text(tab.title) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
            }
            Divider()
        }
        CommandMenu(Text(.ui("menu.mic"))) {
            Button { model.toggleMute() } label: { Text(model.isMuted ? .ui("menu.unmute") : .ui("menu.mute")) }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(!model.canMute)
            Button { model.settings.lightIsOn.toggle() } label: {
                Text(model.settings.lightIsOn ? .ui("menu.lightOff") : .ui("menu.lightOn"))
            }
            .keyboardShortcut("l")
        }
        CommandGroup(replacing: .help) {
            Button { model.system.open(Pages.project) } label: { Text(.ui("about.source")) }
        }
    }

    private func showAbout() {
        let text = [String.ui("about.licence"), .ui("about.credit"), .ui("about.unofficial")].joined(separator: "\n\n")
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: NSColor.secondaryLabelColor,
            ]),
            .applicationVersion: model.version.description,
        ])
        NSApp.activate(ignoringOtherApps: true)
    }
}
