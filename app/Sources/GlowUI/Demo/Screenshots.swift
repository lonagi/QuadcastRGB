// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import GlowCore
import SwiftUI

/// Draws the pictures for the README without opening a window: every screen and state, in every language.
@MainActor
enum Screenshots {
    private static let languages = ["en", "ru"]

    static func run(folder: URL) -> Bool {
        if let index = CommandLine.arguments.firstIndex(of: "--language"), CommandLine.arguments.indices.contains(index + 1) {
            return draw(into: folder.appending(path: CommandLine.arguments[index + 1], directoryHint: .isDirectory))
        }
        // The language of a process is fixed when it starts, so each one gets a process of its own.
        return languages.map { drawInOwnProcess(language: $0, folder: folder) }.allSatisfy { $0 }
    }

    private static func drawInOwnProcess(language: String, folder: URL) -> Bool {
        guard let executable = Bundle.main.executableURL else { return false }
        let process = Process()
        process.executableURL = executable
        process.arguments = [
            "--screenshots", folder.path(percentEncoded: false), "--language", language,
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "ru" ? "ru_RU" : "en_US",
        ]
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    private static func draw(into folder: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for picture in pictures() {
                guard let png = picture.render() else { return false }
                try png.write(to: folder.appending(path: picture.name + ".png"))
                print(picture.name)
            }
            return true
        } catch {
            print(error.localizedDescription)
            return false
        }
    }

    // MARK: The pictures

    private struct Picture {
        var name: String
        var render: () -> Data?
    }

    private static func pictures() -> [Picture] {
        [
            window("light", model { $0.select(named: "Northern lights") }),
            window("light-split", model { model in
                model.select(named: "Deep water")
                model.library.duplicate(model.library.selectedID)
                model.library.rename(model.library.selectedID, to: .ui("demo.sceneName"))
                model.currentScene.top = ZoneStyle(effect: .solid, colors: [RGB(hex: "FF2D8A")!])
                model.currentScene.bottom = ZoneStyle(effect: .wave, colors: ["0038FF", "8A3DFF", "00D5FF"].compactMap { RGB(hex: $0) }, speed: 0.4)
                model.zone = .bottom
            }),
            window("light-voice", model(permission: .notAsked) { $0.select(named: "Voice meter") }),
            window("light-muted", model(sound: .demo.with { $0.isMuted = true }) { $0.select(named: "Campfire") }),
            window("reactions", model(sound: .demo.with { $0.listeners = [.faceTime] }) { model in
                model.select(named: "Tungsten")
                model.reactions.onAir.isOn = true
                model.tab = .reactions
            }),
            window("reactions-edit", model { model in
                model.select(named: "Tungsten")
                model.tab = .reactions
                model.openReaction = .muted
            }),
            window("sound", height: 860, model { model in
                model.select(named: "Studio red")
                model.tab = .sound
                model.holdsGain = true
                model.settings.shortcuts[.toggleMute] = KeyShortcut(keyCode: 46, modifiers: [.control, .option])
                model.settings.shortcuts[.pushToTalk] = KeyShortcut(keyCode: 49, modifiers: [.option])
            }),
            window("sound-muted", model(sound: .demo.with { $0.isMuted = true }) { model in
                model.select(named: "Studio red")
                model.tab = .sound
            }),
            window("sound-permission", model(permission: .denied) { model in
                model.select(named: "Campfire")
                model.tab = .sound
            }),
            window("no-mic", model(link: .noMic, sound: MicAudioState()) { $0.select(named: "Studio red") }),
            window("no-mic-sound", model(link: .noMic, sound: MicAudioState()) { $0.tab = .sound }),
            window("busy", model(link: .busy(DemoLightDriver.mic), hasOldScript: true) { $0.select(named: "Tungsten") }),
            window("failed", model(link: .failed(DemoLightDriver.mic, reason: "USB error 0xE00002C5")) { $0.select(named: "Tungsten") }),
            window("light-small", size: MainView.minimumSize, model { $0.select(named: "Rainbow") }),
            settings(),
            menuBar("menu-bar", model(sound: .demo.with { $0.listeners = [.faceTime] }) { $0.select(named: "Campfire") }),
            menuBar("menu-bar-muted", model(sound: .demo.with { $0.isMuted = true }) { $0.select(named: "Deep water") }),
            menuBar("menu-bar-no-mic", model(link: .noMic, sound: MicAudioState()) { _ in }),
            page("page-cover", PagePictures.coverSize, PagePictures.Cover()),
            page("page-states", PagePictures.statesSize, PagePictures.States()),
            page("page-download", PagePictures.downloadSize, PagePictures.Download()),
        ]
    }

    private static func window(_ name: String, height: CGFloat = MainView.idealSize.height, _ model: @escaping () -> AppModel) -> Picture {
        window(name, size: CGSize(width: MainView.idealSize.width, height: height), model)
    }

    private static func window(_ name: String, size: CGSize, _ model: @escaping () -> AppModel) -> Picture {
        Picture(name: name) {
            renderPNG(of: MainView(model: model()).windowFrame(showsButtons: true), size: size, settle: 0.7)
        }
    }

    private static func settings() -> Picture {
        Picture(name: "settings") {
            let model = model { model in
                model.select(named: "Deep water")
                model.settings.shortcuts[.toggleMute] = KeyShortcut(keyCode: 46, modifiers: [.control, .option])
            }()
            let view = SettingsView(model: model)
            return renderPNG(of: view.windowFrame(showsButtons: false), size: fittingSize(of: view), settle: 0.4)
        }
    }

    private static func menuBar(_ name: String, _ model: @escaping () -> AppModel) -> Picture {
        Picture(name: name) {
            let view = MenuBarView(model: model(), openApp: {}, quit: {})
            return renderPNG(of: view.windowFrame(showsButtons: false), size: fittingSize(of: view), settle: 0.4)
        }
    }

    private static func page(_ name: String, _ size: CGSize, _ view: some View) -> Picture {
        Picture(name: name) { renderPNG(of: view, size: size, settle: 0.4) }
    }

    private static func fittingSize(of view: some View) -> CGSize { NSHostingView(rootView: view).fittingSize }

    // MARK: Demo state

    private static func model(
        link: LightLink = .live(DemoLightDriver.mic), sound: MicAudioState = .demo, permission: MicrophonePermission = .granted,
        hasOldScript: Bool = false, _ setUp: @escaping (AppModel) -> Void
    ) -> () -> AppModel {
        {
            let model = AppModel(
                driver: DemoLightDriver(link: link), audio: DemoMicAudioService(state: sound, permission: permission) { permission == .granted ? 0.7 : 0 },
                store: Store(folder: nil), system: .demo(hasOldBackgroundScript: hasOldScript), version: AppVersion("2.0.0")!
            )
            model.stillTime = 1.3
            model.start()
            model.mainWindowChanged(isOpen: true, isVisible: true)
            setUp(model)
            return model
        }
    }
}

/// Live views rest while their window cannot be seen. In a picture the level meter still has to show a voice.
private struct OffscreenTicker: NSViewRepresentable {
    func makeNSView(context: Context) -> TickerView { TickerView() }
    func updateNSView(_ view: TickerView, context: Context) {}

    final class TickerView: NSView {
        private var timer: Timer?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            timer?.invalidate()
            guard window != nil else { return }
            timer = Timer.scheduledTimer(withTimeInterval: 1 / LightTicker.framesPerSecond, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.window?.contentView.map(Self.refresh) }
            }
        }

        private static func refresh(_ view: NSView) {
            (view as? LightView)?.refresh()
            view.subviews.forEach(refresh)
        }
    }
}

private extension AppModel {
    /// By the English name, whatever the language of the screenshots is.
    func select(named name: String) {
        if let scene = library.scenes.first(where: { $0.name == name }) { select(scene) }
    }
}

private extension ListeningApp {
    static let faceTime = ListeningApp(name: "FaceTime", bundleID: "com.apple.FaceTime")
}

private extension View {
    /// Rounded corners and window buttons, which a window has and a view does not.
    func windowFrame(showsButtons: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return environment(\.lightStandsStill, true).background(OffscreenTicker()).overlay(alignment: .topLeading) {
            if showsButtons {
                HStack(spacing: 8) {
                    ForEach(["FF5F57", "FEBC2E", "28C840"], id: \.self) { hex in
                        Circle().fill(RGB(hex: hex)!.color).frame(width: 12, height: 12)
                    }
                }
                .padding(EdgeInsets(top: 8, leading: 10, bottom: 0, trailing: 0))
            }
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.14), lineWidth: 1) }
    }
}
