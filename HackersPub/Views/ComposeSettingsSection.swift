import ApolloAPI
import SwiftUI

struct ComposeSettingsSection: View {
    private static let visibilities: [GraphQLEnum<HackersPub.PostVisibility>] = [
        .case(.public), .case(.unlisted), .case(.followers), .case(.direct)
    ]

    @Bindable var model: ComposeModel

    var body: some View {
        VStack(spacing: 12) {
            if model.replyToPostId == nil {
                LabeledContent(NSLocalizedString("compose.visibility", comment: "Visibility picker")) {
                    Picker(
                        NSLocalizedString("compose.visibility", comment: "Visibility picker"),
                        selection: $model.visibility
                    ) {
                        if model.visibility == nil {
                            Text(NSLocalizedString("compose.choose", comment: "Nothing chosen yet in a picker"))
                                .tag(GraphQLEnum<HackersPub.PostVisibility>?.none)
                        }
                        ForEach(Self.visibilities, id: \.self) { visibility in
                            Text(ComposeReplyVisibilityPresentation.title(for: visibility))
                                .tag(Optional(visibility))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            } else if let replyContext = model.resolvedReplyContext {
                HStack {
                    Text(NSLocalizedString("compose.visibility", comment: "Visibility picker"))
                    Spacer()
                    Label(
                        ComposeReplyVisibilityPresentation.title(for: replyContext.visibility),
                        systemImage: "lock.fill"
                    )
                    .foregroundStyle(.secondary)
                }
            }

            LabeledContent(NSLocalizedString("compose.quotePolicy", comment: "Who may quote the note")) {
                if model.effectiveVisibility?.allowsQuotes == false {
                    Label(
                        NSLocalizedString("compose.quotePolicy.self", comment: "Only the author may quote"),
                        systemImage: "lock.fill"
                    )
                    .foregroundStyle(.secondary)
                } else {
                    Picker(
                        NSLocalizedString("compose.quotePolicy", comment: "Who may quote the note"),
                        selection: $model.quotePolicy
                    ) {
                        if model.quotePolicy == nil {
                            Text(NSLocalizedString("compose.choose", comment: "Nothing chosen yet in a picker"))
                                .tag(GraphQLEnum<HackersPub.QuotePolicy>?.none)
                        }
                        Text(NSLocalizedString("compose.quotePolicy.everyone", comment: "Everyone may quote"))
                            .tag(Optional(GraphQLEnum<HackersPub.QuotePolicy>.case(.everyone)))
                        Text(NSLocalizedString("compose.quotePolicy.followers", comment: "Followers may quote"))
                            .tag(Optional(GraphQLEnum<HackersPub.QuotePolicy>.case(.followers)))
                        Text(NSLocalizedString("compose.quotePolicy.self", comment: "Only the author may quote"))
                            .tag(Optional(GraphQLEnum<HackersPub.QuotePolicy>.case(.`self`)))
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            }

            Picker(
                NSLocalizedString("compose.language", comment: "Language picker"),
                selection: $model.language
            ) {
                ForEach(ComposeLanguageCatalog.codes, id: \.self) { code in
                    Text(ComposeLanguageCatalog.displayName(for: code)).tag(code)
                }
            }
            .pickerStyle(.menu)

            if let message = model.publishBlocker?.message {
                Label(message, systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .disabled(model.isBusy)
    }
}
