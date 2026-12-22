import SwiftUI

/// Shows the chosen language and opens the list of languages.
struct ComposeLanguageButton: View {
    let language: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(ComposeLanguageCatalog.displayName(for: language))
                Image(systemName: "chevron.right")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .minimumHitTarget()
        }
        .accessibilityLabel(NSLocalizedString("compose.language", comment: "Language picker"))
        .accessibilityValue(ComposeLanguageCatalog.displayName(for: language))
    }
}
