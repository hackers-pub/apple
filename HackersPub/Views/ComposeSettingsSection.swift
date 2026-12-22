import SwiftUI

struct ComposeSettingsSection: View {
    let model: ComposeModel
    let onChooseLanguage: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            if model.replyToPostId == nil {
                LabeledContent(NSLocalizedString("compose.visibility", comment: "Visibility picker")) {
                    ComposeVisibilityPicker(model: model)
                        .labelsHidden()
                }
            } else if let replyContext = model.resolvedReplyContext {
                LabeledContent(NSLocalizedString("compose.visibility", comment: "Visibility picker")) {
                    ComposeLockedSetting(
                        value: ComposeReplyVisibilityPresentation.title(for: replyContext.visibility)
                    )
                }
            }

            LabeledContent(NSLocalizedString("compose.quotePolicy", comment: "Who may quote the note")) {
                if model.effectiveVisibility?.allowsQuotes == false {
                    ComposeLockedSetting(
                        value: NSLocalizedString("compose.quotePolicy.self", comment: "Only the author may quote")
                    )
                } else {
                    ComposeQuotePolicyPicker(model: model)
                        .labelsHidden()
                }
            }

            LabeledContent(NSLocalizedString("compose.language", comment: "Language picker")) {
                ComposeLanguageButton(language: model.language, action: onChooseLanguage)
            }
        }
        .padding()
        .disabled(model.isBusy)
    }
}

private struct ComposeLockedSetting: View {
    let value: String

    var body: some View {
        Label(value, systemImage: "lock.fill")
            .foregroundStyle(.secondaryText)
    }
}
