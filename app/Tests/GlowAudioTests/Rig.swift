// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import Foundation
import GlowCore
@testable import GlowAudio

/// The service on a made-up Mac. The mic has the layout measured on a real QuadCast S.
@MainActor
final class Rig {
    static let builtIn: AudioObjectID = 96
    static let airPods: AudioObjectID = 200
    static let ownPID: pid_t = 4242

    let scheduler = FakeScheduler()
    let hal: FakeHAL
    let permission = FakePermission()
    let meter = FakeCapture()
    let recorder = FakeCapture()
    let player = FakePlayer()
    let directory = FakeDirectory()
    let service: CoreAudioMicService
    private(set) var changes = 0

    init(connected: Bool = true) {
        hal = FakeHAL(scheduler: scheduler)
        service = CoreAudioMicService(
            hal: hal, scheduler: scheduler, permission: permission, meter: meter, checkCapture: recorder, player: player,
            directory: directory, ownPID: Self.ownPID)
        hal.put(.ids([]), .devices)
        hal.put(.ids([]), .processes)
        hal.put(.number(Self.builtIn), .defaultInput, settable: true)
        addDevice(Self.builtIn, name: "MacBook Pro Microphone", uid: "BuiltIn", transport: kAudioDeviceTransportTypeBuiltIn,
                  streams: [kAudioObjectPropertyScopeInput])
        if connected { plugIn() }
        service.onChange = { [unowned self] in changes += 1 }
    }

    func start() {
        service.start()
        scheduler.advance(by: 2)
        hal.forgetWrites()
        changes = 0
    }

    // MARK: Devices

    func addDevice(
        _ id: AudioObjectID, name: String, uid: String, model: String = "", transport: UInt32 = kAudioDeviceTransportTypeUSB,
        streams: [AudioObjectPropertyScope]
    ) {
        hal.put(.text(name), .name, of: id)
        hal.put(.text(uid), .uid, of: id)
        hal.put(.text(model), .modelUID, of: id)
        hal.put(.number(transport), .transport, of: id)
        for scope in streams { hal.put(.ids([id + 1000]), .streams(scope), of: id) }
        hal.put(.ids(hal.ids(.devices, of: .system) + [id]), .devices)
    }

    func addVolume(_ id: AudioObjectID, _ scope: AudioObjectPropertyScope, _ value: Float32, decibels: Float32) {
        for channel in UInt32(1)...2 {
            hal.put(.float(value), .volume(scope, channel), of: id, settable: true)
            hal.put(.float(decibels), .decibels(scope, channel), of: id)
        }
    }

    func plugIn(input: AudioObjectID = 186, output: AudioObjectID? = 180, port: Int = 4103) {
        let stem = "AppleUSBAudioEngine:HP, Inc:HyperX QuadCast S:\(port)"
        let model = "HyperX QuadCast S:03F0:0D8B"
        addVolume(input, kAudioObjectPropertyScopeInput, 1, decibels: 7)
        addVolume(input, kAudioObjectPropertyScopePlayThrough, 0.875, decibels: -9)
        hal.put(.double(48000), .sampleRate, of: input)
        hal.put(.number(0), .mute(kAudioObjectPropertyScopeInput), of: input, settable: true)
        hal.put(.number(1), .mute(kAudioObjectPropertyScopePlayThrough), of: input, settable: true)
        if let output {
            addVolume(output, kAudioObjectPropertyScopeOutput, 0.8125, decibels: -6.625)
            addDevice(output, name: "HyperX QuadCast S", uid: stem + ":1", model: model, streams: [kAudioObjectPropertyScopeOutput])
        }
        addDevice(input, name: "HyperX QuadCast S", uid: stem + ":2", model: model, streams: [kAudioObjectPropertyScopeInput])
    }

    func unplug(_ ids: AudioObjectID...) {
        let gone = ids.isEmpty ? [180, 186] : ids
        gone.forEach(hal.remove)
        hal.put(.ids(hal.ids(.devices, of: .system).filter { !gone.contains($0) }), .devices)
        scheduler.settle()
    }

    /// Another program moves the gain, one channel after the other.
    func someoneSetsGain(_ value: Float32, of input: AudioObjectID = 186) {
        for channel in UInt32(1)...2 { hal.put(.float(value), .gain(channel), of: input) }
        scheduler.settle()
    }

    var gain: Float32? { hal.float(.gain(1), of: 186) }

    // MARK: Processes

    func addProcess(_ id: AudioObjectID, pid: pid_t, bundleID: String = "", records from: [AudioObjectID] = []) {
        hal.put(.number(UInt32(bitPattern: pid)), .processPID, of: id)
        hal.put(.text(bundleID), .processBundleID, of: id)
        hal.put(.number(from.isEmpty ? 0 : 1), .processIsRecording, of: id)
        hal.put(.ids(from), .processInputs, of: id)
        hal.put(.ids(hal.ids(.processes, of: .system) + [id]), .processes)
        scheduler.settle()
    }

    func removeProcess(_ id: AudioObjectID) {
        hal.remove(id)
        hal.put(.ids(hal.ids(.processes, of: .system).filter { $0 != id }), .processes)
        scheduler.settle()
    }
}

extension AudioProperty {
    static func volume(_ scope: AudioObjectPropertyScope, _ channel: UInt32) -> AudioProperty {
        AudioProperty(selector: kAudioDevicePropertyVolumeScalar, scope: scope, element: channel)
    }
    static func decibels(_ scope: AudioObjectPropertyScope, _ channel: UInt32) -> AudioProperty {
        AudioProperty(selector: kAudioDevicePropertyVolumeDecibels, scope: scope, element: channel)
    }
    static func mute(_ scope: AudioObjectPropertyScope) -> AudioProperty {
        AudioProperty(selector: kAudioDevicePropertyMute, scope: scope)
    }
    static func gain(_ channel: UInt32) -> AudioProperty { volume(kAudioObjectPropertyScopeInput, channel) }
}
