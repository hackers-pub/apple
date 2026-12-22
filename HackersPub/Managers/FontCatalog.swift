import UIKit

/// The fonts the picker offers. Listing them is slow, so it happens when the picker opens.
struct FontCatalog: Equatable, Sendable {
    private static let commonCandidates = [
        "New York",
        "Arial",
        "Helvetica",
        "Helvetica Neue",
        "Times New Roman",
        "Courier",
        "Courier New",
        "Avenir",
        "Avenir Next"
    ]

    let common: [String]
    let all: [String]

    init(fontNames: some Sequence<String>, isAvailable: (String) -> Bool) {
        let system = FontSettingsManager.systemFontName
        common = [system] + Self.commonCandidates.filter(isAvailable)
        all = [system] + Set(fontNames).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Runs off the main actor.
    @concurrent static func installed() async -> FontCatalog {
        FontCatalog(
            fontNames: UIFont.familyNames.flatMap(UIFont.fontNames(forFamilyName:)),
            isAvailable: { UIFont(name: $0, size: 12) != nil }
        )
    }
}
