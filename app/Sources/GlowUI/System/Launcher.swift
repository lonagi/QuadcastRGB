// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import GlowCore

/// Starts the app the way the command line asks for: for real, as a demo without hardware, or to draw the screenshots.
@MainActor
public enum Launcher {
    private static var services: (() -> (driver: any LightDriver, audio: any MicAudioService))?

    /// Runs the app and does not come back. The services are made only when they are needed.
    public static func run(services: @escaping () -> (driver: any LightDriver, audio: any MicAudioService)) -> Never {
        let arguments = CommandLine.arguments.dropFirst()
        if let index = arguments.firstIndex(of: "--screenshots") {
            guard arguments.indices.contains(index + 1) else {
                FileHandle.standardError.write(Data("Usage: QuadCastLight --screenshots <folder>\n".utf8))
                exit(2)
            }
            exit(Screenshots.run(folder: URL(filePath: arguments[index + 1], directoryHint: .isDirectory)) ? 0 : 1)
        }
        if !arguments.contains("--demo") {
            if SingleInstance.isAnotherRunning { SingleInstance.showOther() }
            self.services = services
        }
        QuadCastLightApp.main()
        exit(0)
    }

    static func makeModel() -> AppModel {
        let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String).flatMap(AppVersion.init)
        guard let services = services?() else {
            return AppModel(
                driver: DemoLightDriver(), audio: DemoMicAudioService(), store: Store(folder: nil),
                system: .demo(setDockIcon: SystemServices.mac.setDockIcon), version: version ?? AppVersion("2.0.0")!
            )
        }
        return AppModel(
            driver: services.driver, audio: services.audio, store: Store(folder: Store.defaultFolder),
            system: .mac, version: version ?? AppVersion("0.0.0")!
        )
    }
}
