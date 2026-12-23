// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// The main window: the room with the mic on the left, its controls on the right.
struct MainView: View {
    @Bindable var model: AppModel

    static let minimumSize = CGSize(width: 860, height: 580)
    static let idealSize = CGSize(width: 960, height: 640)
    static let margin: CGFloat = 20

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                StagePane(model: model)
                    .frame(width: min(max(geometry.size.width * 0.4, 344), 560))
                VStack(spacing: 0) {
                    header.padding(.horizontal, Self.margin).padding(.top, 14).padding(.bottom, 12)
                    ScrollView {
                        tab
                            .padding(.horizontal, Self.margin)
                            .padding(.top, 4)
                            .padding(.bottom, 20)
                            .frame(maxWidth: 720)
                            .frame(maxWidth: .infinity)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    // A mouse would bring wide scroll bars that push the panels aside.
                    .scrollIndicators(.never)
                }
            }
        }
        .frame(minWidth: Self.minimumSize.width, minHeight: Self.minimumSize.height)
        .background(Theme.room)
        .ignoresSafeArea()
        .glowTheme(isAnimated: model.decision.scene?.isAnimated ?? false, scene: model.decision.scene?.id) { model.frame(at: $0) }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 10) {
            GlowTabs(.ui("tabs.title"), selection: $model.tab, options: MainTab.allCases.map { .init($0, $0.title) })
            SettingsLink { Label { Text(.ui("settings.title")) } icon: { Image(systemName: "gearshape") } }
                .buttonStyle(.glowIcon)
                .help(Text(.ui("settings.title")))
        }
    }

    @ViewBuilder private var tab: some View {
        switch model.tab {
        case .light: LightTab(model: model)
        case .reactions: ReactionsTab(model: model)
        case .sound: SoundTab(model: model)
        }
    }
}

extension MainTab {
    var title: LocalizedStringResource {
        switch self {
        case .light: .ui("tab.light")
        case .reactions: .ui("tab.reactions")
        case .sound: .ui("tab.sound")
        }
    }
}
