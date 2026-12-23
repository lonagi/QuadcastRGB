// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import Foundation
import GlowCore

/// Which apps record from the mic right now. macOS tells this without any permission.
///
/// A Mac has some 50 processes connected to CoreAudio, so each one is asked once when it appears and after that only
/// when its own notifications arrive. "Are you recording?" is by far the slowest question (0.9 ms, measured), so it
/// goes only to processes that use this mic.
@MainActor
final class RecordingApps {
    private struct Client {
        var pid: pid_t
        var isRecordingHere = false
        /// Looked up when the process first records from the mic.
        var app: ListeningApp?
        var listeners: [HALListener] = []
    }

    private let hal: any AudioHAL
    private let scheduler: any Scheduler
    private let directory: any AppDirectory
    private let ownPID: pid_t
    private let onChange: @MainActor () -> Void

    private var clients: [AudioObjectID: Client] = [:]
    private var listListener: HALListener?
    private var listIsStale = false
    private var staleClients: Set<AudioObjectID> = []
    private lazy var update = Coalesced(scheduler) { [weak self] in self?.refresh() }

    private(set) var apps: [ListeningApp] = []
    var microphone: AudioObjectID? { didSet { if microphone != oldValue { askEveryone() } } }

    init(
        hal: any AudioHAL, scheduler: any Scheduler, directory: any AppDirectory, ownPID: pid_t,
        onChange: @escaping @MainActor () -> Void
    ) {
        self.hal = hal
        self.scheduler = scheduler
        self.directory = directory
        self.ownPID = ownPID
        self.onChange = onChange
    }

    func start() {
        listListener = hal.listen(to: .processes, of: .system) { [weak self] in
            self?.listIsStale = true
            self?.update.trigger()
        }
        syncList()
        askEveryone()
    }

    func stop() {
        update.cancel()
        listListener?.cancel()
        listListener = nil
        for id in clients.keys { forget(id) }
        listIsStale = false
        staleClients = []
        rebuild()
    }

    private func refresh() {
        if listIsStale { syncList() }
        for id in staleClients { ask(id) }
        staleClients = []
        rebuild()
    }

    private func askEveryone() {
        for id in clients.keys { ask(id) }
        staleClients = []
        rebuild()
    }

    private func syncList() {
        listIsStale = false
        let current = Set(hal.ids(.processes, of: .system))
        for id in clients.keys where !current.contains(id) { forget(id) }
        for id in current where clients[id] == nil {
            guard let pid = hal.number(.processPID, of: id).map(pid_t.init(bitPattern:)) else { continue }
            clients[id] = Client(pid: pid)
            // Our own level meter and mic check must never look like somebody listening.
            guard pid != ownPID else { continue }
            // Seen on a real Mac: an app that starts or stops recording changes both, but often only the change
            // of its input list is announced.
            clients[id]?.listeners = [follow(.processIsRecording, of: id), follow(.processInputs, of: id)]
            staleClients.insert(id)
        }
    }

    private func ask(_ id: AudioObjectID) {
        guard let client = clients[id], client.pid != ownPID else { return }
        clients[id]?.isRecordingHere = microphone.map { microphone in
            hal.ids(.processInputs, of: id).contains(microphone) && hal.number(.processIsRecording, of: id) == 1
        } ?? false
    }

    private func follow(_ property: AudioProperty, of id: AudioObjectID) -> HALListener {
        hal.listen(to: property, of: id) { [weak self] in
            self?.staleClients.insert(id)
            self?.update.trigger()
        }
    }

    private func forget(_ id: AudioObjectID) {
        clients.removeValue(forKey: id)?.listeners.forEach { $0.cancel() }
    }

    private func rebuild() {
        var found: [String: ListeningApp] = [:]
        for (id, client) in clients where client.isRecordingHere {
            let app = client.app ?? directory.app(pid: client.pid, bundleID: bundleID(of: id))
            clients[id]?.app = app
            found[app.id] = app
        }
        let sorted = found.values.sorted { ($0.name.lowercased(), $0.id) < ($1.name.lowercased(), $1.id) }
        guard sorted != apps else { return }
        apps = sorted
        onChange()
    }

    private func bundleID(of id: AudioObjectID) -> String? {
        hal.text(.processBundleID, of: id).flatMap { $0.isEmpty ? nil : $0 }
    }
}
