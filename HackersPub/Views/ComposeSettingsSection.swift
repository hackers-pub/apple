import ApolloAPI
import SwiftUI

struct ComposeSettingsSection: View {
    @Bindable var model: ComposeModel

    var body: some View {
        VStack(spacing: 12) {
            if model.replyToPostId == nil {
                Picker(
                    NSLocalizedString("compose.visibility", comment: "Visibility picker"),
                    selection: $model.visibility
                ) {
                    Text(NSLocalizedString("compose.visibility.public", comment: "Public visibility"))
                        .tag(GraphQLEnum<HackersPub.PostVisibility>.case(.public))
                    Text(NSLocalizedString("compose.visibility.unlisted", comment: "Unlisted visibility"))
                        .tag(GraphQLEnum<HackersPub.PostVisibility>.case(.unlisted))
                    Text(NSLocalizedString("compose.visibility.followers", comment: "Followers visibility"))
                        .tag(GraphQLEnum<HackersPub.PostVisibility>.case(.followers))
                }
                .pickerStyle(.segmented)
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

            Picker(
                NSLocalizedString("compose.language", comment: "Language picker"),
                selection: $model.language
            ) {
                ForEach(ComposeLanguageCatalog.codes, id: \.self) { code in
                    Text(ComposeLanguageCatalog.displayName(for: code)).tag(code)
                }
            }
            .pickerStyle(.menu)
        }
        .padding()
        .disabled(model.isBusy)
    }
}
