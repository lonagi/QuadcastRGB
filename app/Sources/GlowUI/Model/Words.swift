// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// Finds the translations. SwiftUI looks in the main bundle by default, ours are in the module's own bundle.
enum Words {
    /// The .lproj folder of the language the user reads. Chosen here and not by the system,
    /// because for anything but the main bundle macOS only offers languages the app itself declares.
    static let bundle: Bundle = {
        let resources = resourceBundle
        let language = Bundle.preferredLocalizations(
            from: resources.localizations.filter { $0 != "Base" }, forPreferences: Locale.preferredLanguages
        ).first
        return language
            .flatMap { resources.path(forResource: $0, ofType: "lproj") }
            .flatMap(Bundle.init(path:)) ?? resources
    }()

    /// Translates a reason the services give in English. One we do not know stays English: better than nothing.
    static func translated(_ reason: String) -> String {
        bundle.localizedString(forKey: reason, value: reason, table: nil)
    }

    /// Numbers and lists follow the language of the words around them.
    static let locale: Locale = {
        let language = bundle.bundleURL.deletingPathExtension().lastPathComponent
        return Locale.current.language.languageCode?.identifier == language ? .current : Locale(identifier: language)
    }()

    /// Older toolchains generate a `Bundle.module` that does not look inside an app's Resources folder.
    static var resourceBundle: Bundle {
        Bundle.main.resourceURL
            .flatMap { Bundle(url: $0.appending(path: "QuadCastLight_GlowUI.bundle")) } ?? .module
    }
}

extension LocalizedStringResource {
    /// A text from our own Localizable.strings.
    static func ui(_ key: String.LocalizationValue) -> LocalizedStringResource {
        LocalizedStringResource(key, bundle: .atURL(Words.bundle.bundleURL))
    }
}

extension String {
    static func ui(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: Words.bundle)
    }
}
