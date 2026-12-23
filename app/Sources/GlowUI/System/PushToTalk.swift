// SPDX-License-Identifier: GPL-2.0-only

/// Decides about mute while push to talk is on: muted unless the key is held.
/// Every method returns the mute state to set, nil means leave the mic alone.
struct PushToTalk: Equatable {
    private(set) var isEngaged = false
    private(set) var isHeld = false
    /// What to go back to when push to talk is turned off.
    private(set) var mutedBefore = false

    /// `mutedBefore` from the settings wins when the app did not get to clean up last time.
    mutating func engage(isMuted: Bool, savedMutedBefore: Bool?) -> Bool? {
        guard !isEngaged else { return nil }
        isEngaged = true
        isHeld = false
        mutedBefore = savedMutedBefore ?? isMuted
        return true
    }

    mutating func press() -> Bool? {
        guard isEngaged, !isHeld else { return nil }
        isHeld = true
        return false
    }

    mutating func release() -> Bool? {
        guard isEngaged, isHeld else { return nil }
        isHeld = false
        return true
    }

    /// What the mic has to be right now, for when it may have forgotten.
    var wantedMute: Bool? { isEngaged ? !isHeld : nil }

    mutating func disengage() -> Bool? {
        guard isEngaged else { return nil }
        defer { self = PushToTalk() }
        return mutedBefore
    }
}
