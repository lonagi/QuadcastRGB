// SPDX-License-Identifier: GPL-2.0-only
import Foundation

// The contract between the UI and the hardware. The app passes in the real services,
// previews, screenshots and tests pass in the demo ones.

/// One clock for the mic and the on-screen preview, so both show the same moment of an effect.
public enum LightClock {
    public static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

public struct MicModel: Hashable, Sendable {
    public var name: String
    public var vendorID: Int
    public var productID: Int
    public init(name: String, vendorID: Int, productID: Int) {
        self.name = name
        self.vendorID = vendorID
        self.productID = productID
    }
}

/// State of the connection to the mic's light.
public enum LightLink: Hashable, Sendable {
    /// No supported mic is plugged in.
    case noMic
    case connecting
    /// Frames are reaching the mic.
    case live(MicModel)
    /// Another program holds the light (for example the quadcastrgb command line tool).
    case busy(MicModel)
    case failed(MicModel, reason: String)
}

public protocol LightDriver: AnyObject, Sendable {
    /// Starts looking for a mic and keeps the light alive through replugs, USB resets and sleep.
    func start()
    /// Stops sending and lets go of the mic. Returns fast: it runs while the app quits.
    func stop()
    /// Shows a scene until the next call. nil turns the light off. Safe to call many times a second.
    func show(_ scene: LightScene?)
    /// Tries again right away, for example after `busy`.
    func retry()
    /// Current voice level 0...1 for the voice effect. Called from the driver's own queue.
    func setVoiceLevelSource(_ source: @escaping @Sendable () -> Double)
    /// Yields the current state first, then every change.
    var links: AsyncStream<LightLink> { get }
}

public struct ListeningApp: Hashable, Identifiable, Sendable {
    public var id: String { bundleID ?? name }
    public var name: String
    public var bundleID: String?
    public init(name: String, bundleID: String?) { self.name = name; self.bundleID = bundleID }
}

/// A volume-like control. nil in `MicAudioState` means this mic does not have it.
public struct LevelControl: Hashable, Sendable {
    /// 0...1
    public var value: Double
    public var decibels: Double?
    public init(value: Double, decibels: Double? = nil) { self.value = value; self.decibels = decibels }
}

/// Everything the Sound tab shows, read from the system.
public struct MicAudioState: Hashable, Sendable {
    public var isPresent = false
    /// Goes up whenever the mic may have forgotten its settings: plugged in, woken up, or its mute control has just arrived.
    public var connection = 0
    public var name = ""
    public var gain: LevelControl?
    public var isMuted: Bool?
    /// "Hear yourself" in the headphones plugged into the mic.
    public var monitorIsOn: Bool?
    public var monitorLevel: LevelControl?
    /// The headphone jack on the mic.
    public var headphones: LevelControl?
    public var isDefaultInput = false
    /// Other apps recording from this mic right now. Never includes this app.
    public var listeners: [ListeningApp] = []
    public init() {}
}

public enum MicCheckPhase: Hashable, Sendable {
    case idle
    case recording(secondsLeft: Double)
    case playing(progress: Double)
    case failed(String)
}

public enum MicrophonePermission: Sendable { case notAsked, granted, denied }

@MainActor
public protocol MicAudioService: AnyObject {
    var state: MicAudioState { get }
    var micCheck: MicCheckPhase { get }
    /// Called on the main actor after `state` or `micCheck` changes.
    var onChange: (() -> Void)? { get set }

    func start()
    func stop()

    func setGain(_ value: Double)
    func setMuted(_ muted: Bool)
    func setMonitor(on: Bool)
    func setMonitorLevel(_ value: Double)
    func setHeadphones(_ value: Double)

    /// Puts the gain back whenever another app changes it. nil stops guarding.
    var lockedGain: Double? { get set }
    /// Switches the Mac's input back to this mic when headphones or another device take it.
    var keepsDefaultInput: Bool { get set }

    var permission: MicrophonePermission { get }
    func requestPermission() async -> Bool
    /// Live level needs the microphone permission and shows the orange dot in the menu bar,
    /// so it runs only while something needs it.
    func setMetering(_ on: Bool)
    /// Smoothed level 0...1. Safe to call from any thread at any rate.
    nonisolated var level: @Sendable () -> Double { get }

    /// Records a few seconds and plays them back. Nothing is written to disk.
    func startMicCheck()
    func cancelMicCheck()
}
