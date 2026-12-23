// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// Every string the components bring themselves, from `Components.strings`.
enum ComponentText: String, CaseIterable {
    case zoneTop = "zone.top"
    case zoneBottom = "zone.bottom"
    case zoneTopEdit = "zone.top.edit"
    case zoneBottomEdit = "zone.bottom.edit"
    case zoneHint = "zone.hint"
    case sensor = "sensor"
    case sensorMute = "sensor.mute"
    case sensorUnmute = "sensor.unmute"
    case stateMuted = "state.muted"
    case gain = "gain"
    case gainHint = "gain.hint"
    case stage = "stage"

    case colorField = "color.field"
    case colorHue = "color.hue"
    case colorSaturation = "color.saturation"
    case colorBrightness = "color.brightness"
    case colorHex = "color.hex"
    case colorHexError = "color.hex.error"
    case colorSuggestions = "color.suggestions"
    case warmWhite = "color.warmWhite"
    case amber = "color.amber"
    case red = "color.red"
    case pink = "color.pink"
    case violet = "color.violet"
    case blue = "color.blue"
    case cyan = "color.cyan"
    case green = "color.green"

    case meter = "meter"
    case meterQuiet = "meter.quiet"
    case meterGood = "meter.good"
    case meterLoud = "meter.loud"
    case meterIdle = "meter.idle"

    static let bundle = Words.bundle
    var text: String { Self.bundle.localizedString(forKey: rawValue, value: nil, table: "Components") }
}
