import Foundation

/// Count strings whose plural forms live in Localizable.stringsdict.
enum L10nPlural {
    static func string(_ key: String, _ count: Int) -> String {
        String.localizedStringWithFormat(NSLocalizedString(key, comment: "Plural count"), count)
    }
}
