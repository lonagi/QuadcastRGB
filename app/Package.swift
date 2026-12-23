// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "QuadCastLight",
    defaultLocalization: "en",
    platforms: [.macOS("14.2")],
    products: [
        .executable(name: "QuadCastLight", targets: ["QuadCastLight"]),
    ],
    targets: [
        // Models, effect maths and USB packet layout. Pure code: no USB, no audio, no UI.
        .target(name: "GlowCore"),
        // Talks to the mic's light over USB.
        .target(name: "GlowUSB", dependencies: ["GlowCore"], linkerSettings: [
            .linkedFramework("IOKit"), .linkedFramework("IOUSBHost"),
        ]),
        // Gain, mute, monitoring and input selection through CoreAudio.
        .target(name: "GlowAudio", dependencies: ["GlowCore"], linkerSettings: [
            .linkedFramework("CoreAudio"), .linkedFramework("AVFoundation"),
        ]),
        // SwiftUI views and the app model. Depends on protocols from GlowCore only,
        // so every screen also runs on the demo services.
        .target(name: "GlowUI", dependencies: ["GlowCore"], resources: [.process("Resources")]),
        // Entry point: wires the real services into the UI.
        .executableTarget(name: "QuadCastLight", dependencies: ["GlowCore", "GlowUSB", "GlowAudio", "GlowUI"]),
        .testTarget(name: "GlowCoreTests", dependencies: ["GlowCore"]),
        .testTarget(name: "GlowUSBTests", dependencies: ["GlowUSB", "GlowCore"]),
        .testTarget(name: "GlowAudioTests", dependencies: ["GlowAudio", "GlowCore"]),
        .testTarget(name: "GlowUITests", dependencies: ["GlowUI", "GlowCore"]),
    ],
    swiftLanguageModes: [.v6]
)
