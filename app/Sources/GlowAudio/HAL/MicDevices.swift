// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio

/// The mic as CoreAudio shows it: two devices with the same name, one records, one is the headphone jack.
struct MicDevices: Equatable {
    var name: String
    /// Id of the input device that stays the same until the mic is unplugged.
    var uid: String
    var input: AudioObjectID
    /// nil when the headphone side is missing or has not appeared yet.
    var output: AudioObjectID?
}

@MainActor
enum MicFinder {
    private static let names = ["QuadCast", "DuoCast"]

    private struct Candidate {
        var id: AudioObjectID
        var name: String
        var uid: String
        var model: String?
        var records: Bool
        var plays: Bool

        /// "AppleUSBAudioEngine:HP, Inc:HyperX QuadCast S:4103:2" without the last number:
        /// the same for both halves of one mic, different for two mics of the same model.
        var stem: Substring { uid.lastIndex(of: ":").map { uid[..<$0] } ?? uid[...] }
    }

    /// With several mics connected the one in use stays, then the Mac's current input wins.
    static func find(in hal: any AudioHAL, current: String?) -> MicDevices? {
        let candidates = hal.ids(.devices, of: .system).compactMap { candidate($0, in: hal) }
        let mics = candidates.filter(\.records).sorted { $0.uid < $1.uid }
        let defaultInput = hal.number(.defaultInput, of: .system)
        guard let mic = mics.first(where: { $0.uid == current })
            ?? mics.first(where: { $0.id == defaultInput })
            ?? mics.first
        else { return nil }
        return MicDevices(name: mic.name, uid: mic.uid, input: mic.id, output: output(of: mic, among: candidates))
    }

    private static func candidate(_ id: AudioObjectID, in hal: any AudioHAL) -> Candidate? {
        guard let name = hal.text(.name, of: id), names.contains(where: name.localizedCaseInsensitiveContains),
              hal.number(.transport, of: id) == kAudioDeviceTransportTypeUSB,
              let uid = hal.text(.uid, of: id)
        else { return nil }
        return Candidate(
            id: id, name: name, uid: uid, model: hal.text(.modelUID, of: id),
            records: !hal.ids(.streams(kAudioObjectPropertyScopeInput), of: id).isEmpty,
            plays: !hal.ids(.streams(kAudioObjectPropertyScopeOutput), of: id).isEmpty)
    }

    private static func output(of mic: Candidate, among candidates: [Candidate]) -> AudioObjectID? {
        if mic.plays { return mic.id }
        let outputs = candidates.filter(\.plays)
        if let twin = outputs.first(where: { $0.stem == mic.stem }) { return twin.id }
        // A guess is fine only when there is nothing to confuse it with.
        let sameModel = outputs.filter { $0.model != nil && $0.model == mic.model }
        return sameModel.count == 1 && candidates.filter(\.records).count == 1 ? sameModel[0].id : nil
    }
}
