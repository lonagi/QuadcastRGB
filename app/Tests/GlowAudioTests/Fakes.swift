// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import Foundation
import GlowCore
@testable import GlowAudio

/// Time that moves only when a test says so.
@MainActor
final class FakeScheduler: Scheduler {
    private var now_: TimeInterval = 1000
    private var planned: [Int: (time: TimeInterval, action: @MainActor () -> Void)] = [:]
    private var last = 0

    var now: TimeInterval { now_ }
    var plannedCount: Int { planned.count }

    func after(_ delay: TimeInterval, _ action: @escaping @MainActor () -> Void) -> ScheduledWork {
        last += 1
        let id = last
        planned[id] = (now_ + delay, action)
        return ScheduledWork { [weak self] in self?.planned[id] = nil }
    }

    /// Runs everything due in the next `seconds`, in order, including what gets planned on the way.
    func advance(by seconds: TimeInterval) {
        let end = now_ + seconds
        while let next = planned.filter({ $0.value.time <= end }).min(by: { ($0.value.time, $0.key) < ($1.value.time, $1.key) }) {
            planned[next.key] = nil
            now_ = max(now_, next.value.time)
            next.value.action()
        }
        now_ = end
    }

    /// Lets everything that waits for "the next moment" happen.
    func settle() { advance(by: 0) }
}

/// CoreAudio as a table of values.
@MainActor
final class FakeHAL: AudioHAL {
    enum Value: Equatable { case float(Float32), double(Float64), number(UInt32), ids([AudioObjectID]), text(String) }
    struct Key: Hashable {
        var object: AudioObjectID
        var property: AudioProperty
    }

    private let scheduler: FakeScheduler
    private var values: [Key: Value] = [:]
    private var settable: Set<Key> = []
    private var listeners: [Key: [Int: @MainActor () -> Void]] = [:]
    private var lastListener = 0

    /// Everything the service wrote.
    private(set) var writes: [(key: Key, value: Value)] = []
    /// How the device rounds a volume.
    var rounding: (Float32) -> Float32 = { $0 }
    /// How long the device takes to answer a write.
    var answerDelay: TimeInterval = 0
    var ignoresWrites = false
    /// Another program reacting to a change.
    var afterWrite: ((Key) -> Void)?

    init(scheduler: FakeScheduler) { self.scheduler = scheduler }

    var listenerCount: Int { listeners.values.reduce(0) { $0 + $1.count } }
    func writes(to property: AudioProperty) -> [Value] { writes.filter { $0.key.property == property }.map(\.value) }
    func forgetWrites() { writes = [] }

    /// Changes a value from outside, the way another program or a cable does, and tells the listeners.
    func put(_ value: Value, _ property: AudioProperty, of object: AudioObjectID = .system, settable isSettable: Bool = false) {
        let key = Key(object: object, property: property)
        if isSettable { settable.insert(key) }
        guard values[key] != value else { return }
        values[key] = value
        notify(property, of: object)
    }

    /// A change nobody is told about.
    func putSilently(_ value: Value, _ property: AudioProperty, of object: AudioObjectID) {
        values[Key(object: object, property: property)] = value
    }

    func notify(_ property: AudioProperty, of object: AudioObjectID = .system) {
        listeners[Key(object: object, property: property)]?.values.forEach { $0() }
    }

    func remove(_ object: AudioObjectID) {
        values = values.filter { $0.key.object != object }
        settable = settable.filter { $0.object != object }
    }

    func isSettable(_ property: AudioProperty, of object: AudioObjectID) -> Bool {
        settable.contains(Key(object: object, property: property))
    }
    func float(_ property: AudioProperty, of object: AudioObjectID) -> Float32? {
        if case .float(let value) = values[Key(object: object, property: property)] { value } else { nil }
    }
    func double(_ property: AudioProperty, of object: AudioObjectID) -> Float64? {
        if case .double(let value) = values[Key(object: object, property: property)] { value } else { nil }
    }
    func number(_ property: AudioProperty, of object: AudioObjectID) -> UInt32? {
        if case .number(let value) = values[Key(object: object, property: property)] { value } else { nil }
    }
    func ids(_ property: AudioProperty, of object: AudioObjectID) -> [AudioObjectID] {
        if case .ids(let value) = values[Key(object: object, property: property)] { value } else { [] }
    }
    func text(_ property: AudioProperty, of object: AudioObjectID) -> String? {
        if case .text(let value) = values[Key(object: object, property: property)] { value } else { nil }
    }

    func set(_ property: AudioProperty, of object: AudioObjectID, to value: Float32) {
        write(.float(value), storing: .float(rounding(value)), property, of: object)
    }
    func set(_ property: AudioProperty, of object: AudioObjectID, to value: UInt32) {
        write(.number(value), storing: .number(value), property, of: object)
    }

    private func write(_ value: Value, storing stored: Value, _ property: AudioProperty, of object: AudioObjectID) {
        let key = Key(object: object, property: property)
        writes.append((key, value))
        guard !ignoresWrites, values[key] != nil else { return }
        let answer = { @MainActor [weak self] in
            self?.put(stored, property, of: object)
            self?.afterWrite?(key)
        }
        if answerDelay > 0 { _ = scheduler.after(answerDelay, answer) } else { answer() }
    }

    func listen(to property: AudioProperty, of object: AudioObjectID, _ handler: @escaping @MainActor () -> Void) -> HALListener {
        lastListener += 1
        let id = lastListener
        let key = Key(object: object, property: property)
        listeners[key, default: [:]][id] = handler
        return HALListener { [weak self] in self?.listeners[key]?[id] = nil }
    }
}

@MainActor
final class FakePermission: PermissionSource {
    var status = MicrophonePermission.granted
    var answer = true
    func request() async -> Bool {
        status = answer ? .granted : .denied
        return answer
    }
}

/// The service calls a capture on the main actor only, so the fake may live there.
@MainActor
final class FakeCapture: MicCapture {
    private(set) var device: AudioObjectID?
    private(set) var keepSeconds = 0.0
    private(set) var starts = 0
    var reading = TapReading()
    var recording = Recording(samples: [0, 0.5, -0.25], sampleRate: 48000)
    /// Holds back the answer to `finish`, as the real queue does.
    var holdsAnswer = false
    private(set) var heldAnswer: (@MainActor () -> Void)?

    nonisolated func start(device: AudioObjectID, keepSeconds: Double) {
        MainActor.assumeIsolated {
            self.device = device
            self.keepSeconds = keepSeconds
            starts += 1
            reading = TapReading()
        }
    }
    nonisolated func stop() { MainActor.assumeIsolated { device = nil } }
    nonisolated func finish(_ done: @escaping @MainActor (Recording) -> Void) {
        MainActor.assumeIsolated {
            device = nil
            let recording = recording
            if holdsAnswer { heldAnswer = { done(recording) } } else { done(recording) }
        }
    }
    nonisolated func read() -> TapReading { MainActor.assumeIsolated { reading } }

    /// One more piece of sound arrived.
    func receive(seconds: Double) {
        reading.buffers += 1
        reading.recorded = min(keepSeconds, reading.recorded + seconds)
        reading.isFull = reading.recorded >= keepSeconds - 0.0001
    }
}

@MainActor
final class FakePlayer: ClipPlayer {
    private(set) var played: Recording?
    var progress: Double?
    var works = true
    func play(_ recording: Recording) -> Bool {
        guard works else { return false }
        played = recording
        progress = 0
        return true
    }
    func stop() { progress = nil }
}

@MainActor
final class FakeDirectory: AppDirectory {
    private(set) var questions = 0
    var names: [pid_t: ListeningApp] = [:]
    func app(pid: pid_t, bundleID: String?) -> ListeningApp {
        questions += 1
        return names[pid] ?? ListeningApp(name: "App \(pid)", bundleID: bundleID)
    }
}
