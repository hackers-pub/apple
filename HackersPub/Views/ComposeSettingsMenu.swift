import SwiftUI

/// The settings of `ComposeSettingsSection` as a toolbar menu, for screens too short to show both
/// the settings and the text.
struct ComposeSettingsMenu: View {
    let model: ComposeModel
    let onChooseLanguage: () -> Void

    private var visibilityTitle: String {
        model.effectiveVisibility.map(ComposeReplyVisibilityPresentation.title)
            ?? NSLocalizedString("compose.choose", comment: "Nothing chosen yet in a picker")
    }

    var body: some View {
        Menu(
            NSLocalizedString("compose.settings", comment: "Menu with visibility, quote policy and language"),
            systemImage: "slider.horizontal.3"
        ) {
            if model.replyToPostId == nil {
                ComposeVisibilityPicker(model: model)
            } else {
                ComposeLockedMenuItem(
                    title: NSLocalizedString("compose.visibility", comment: "Visibility picker"),
                    value: visibilityTitle
                )
            }

            if model.effectiveVisibility?.allowsQuotes == false {
                ComposeLockedMenuItem(
                    title: NSLocalizedString("compose.quotePolicy", comment: "Who may quote the note"),
                    value: NSLocalizedString("compose.quotePolicy.self", comment: "Only the author may quote")
                )
            } else {
                ComposeQuotePolicyPicker(model: model)
            }

            Button(action: onChooseLanguage) {
                Text(NSLocalizedString("compose.language", comment: "Language picker"))
                Text(ComposeLanguageCatalog.displayName(for: model.language))
                Image(systemName: "character.bubble")
            }
        }
        .accessibilityValue(visibilityTitle)
        .disabled(model.isBusy)
    }
}

/// A setting that cannot be changed for this note.
private struct ComposeLockedMenuItem: View {
    let title: String
    let value: String

    var body: some View {
        Button {} label: {
            Text(title)
            Text(value)
            Image(systemName: "lock.fill")
        }
        .disabled(true)
    }
}
