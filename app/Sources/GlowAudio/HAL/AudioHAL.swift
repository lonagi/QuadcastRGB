// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio

/// `AudioObjectPropertyAddress` that can be a dictionary key.
struct AudioProperty: Hashable, Sendable {
    var selector: AudioObjectPropertySelector
    var scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    var element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain

    var address: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }
}

extension AudioProperty {
    static let devices = AudioProperty(selector: kAudioHardwarePropertyDevices)
    static let defaultInput = AudioProperty(selector: kAudioHardwarePropertyDefaultInputDevice)
    static let serviceRestarted = AudioProperty(selector: kAudioHardwarePropertyServiceRestarted)
    /// 1 lets the Mac fall asleep while this app listens. Says nothing about other apps.
    static let sleepingIsAllowed = AudioProperty(selector: kAudioHardwarePropertySleepingIsAllowed)
    static let processes = AudioProperty(selector: kAudioHardwarePropertyProcessObjectList)

    static let name = AudioProperty(selector: kAudioObjectPropertyName)
    static let uid = AudioProperty(selector: kAudioDevicePropertyDeviceUID)
    static let modelUID = AudioProperty(selector: kAudioDevicePropertyModelUID)
    static let transport = AudioProperty(selector: kAudioDevicePropertyTransportType)
    static let sampleRate = AudioProperty(selector: kAudioDevicePropertyNominalSampleRate)
    static func streams(_ scope: AudioObjectPropertyScope) -> AudioProperty {
        AudioProperty(selector: kAudioDevicePropertyStreams, scope: scope)
    }

    static let processPID = AudioProperty(selector: kAudioProcessPropertyPID)
    static let processBundleID = AudioProperty(selector: kAudioProcessPropertyBundleID)
    static let processIsRecording = AudioProperty(selector: kAudioProcessPropertyIsRunningInput)
    static let processInputs = AudioProperty(selector: kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeInput)
}

/// The part of CoreAudio the service needs. Tests replace it with a fake, so none of them touches a real device.
@MainActor
protocol AudioHAL: AnyObject {
    func isSettable(_ property: AudioProperty, of object: AudioObjectID) -> Bool
    func float(_ property: AudioProperty, of object: AudioObjectID) -> Float32?
    func double(_ property: AudioProperty, of object: AudioObjectID) -> Float64?
    /// Any 32-bit integer: flags, object ids, process ids.
    func number(_ property: AudioProperty, of object: AudioObjectID) -> UInt32?
    func ids(_ property: AudioProperty, of object: AudioObjectID) -> [AudioObjectID]
    func text(_ property: AudioProperty, of object: AudioObjectID) -> String?
    func set(_ property: AudioProperty, of object: AudioObjectID, to value: Float32)
    func set(_ property: AudioProperty, of object: AudioObjectID, to value: UInt32)
    /// `handler` runs until the returned listener is cancelled.
    func listen(to property: AudioProperty, of object: AudioObjectID, _ handler: @escaping @MainActor () -> Void) -> HALListener
}

extension AudioObjectID {
    /// The object behind everything that is not about one device: the device list, the default input.
    static let system = AudioObjectID(kAudioObjectSystemObject)
}

extension AudioHAL {
    /// Where a control lives: the main element when the device has one, otherwise every channel that has its own.
    /// The QuadCast S keeps mute on the main element and volumes on channels 1 and 2.
    func settableElements(
        _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, of device: AudioObjectID
    ) -> [AudioObjectPropertyElement] {
        let property = AudioProperty(selector: selector, scope: scope)
        if isSettable(property, of: device) { return [property.element] }
        return (1...8).filter { isSettable(AudioProperty(selector: selector, scope: scope, element: $0), of: device) }
    }
}

@MainActor
final class HALListener {
    private var onCancel: (@MainActor () -> Void)?
    init(onCancel: @escaping @MainActor () -> Void) { self.onCancel = onCancel }
    func cancel() {
        onCancel?()
        onCancel = nil
    }
}
