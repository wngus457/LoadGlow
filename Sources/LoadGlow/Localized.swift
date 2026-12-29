import Foundation

/// Korean or Japanese only when it is the Mac's first language, and English for everyone else. Left to itself, macOS
/// would also pick Korean for a Mac set to French first and Korean second.
func appLanguage(for preferred: [String]) -> String {
    let first = preferred.first.flatMap { Locale(identifier: $0).language.languageCode?.identifier }
    return first == "ko" || first == "ja" ? first! : "en"
}

private let strings = Bundle.main.url(forResource: appLanguage(for: Locale.preferredLanguages), withExtension: "lproj")
    .flatMap(Bundle.init(url:)) ?? .main

/// The text for a key in Localization/<language>.lproj/Localizable.strings. The keys are the English texts.
func localized(_ key: String.LocalizationValue) -> String { String(localized: key, bundle: strings) }
