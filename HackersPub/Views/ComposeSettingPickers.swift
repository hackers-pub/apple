import ApolloAPI
import SwiftUI

/// Who sees the note. A reply always follows the post it answers, so there it is only shown.
struct ComposeVisibilityPicker: View {
    private static let visibilities: [GraphQLEnum<HackersPub.PostVisibility>] = [
        .case(.public), .case(.unlisted), .case(.followers), .case(.direct)
    ]

    @Bindable var model: ComposeModel

    var body: some View {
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
        .pickerStyle(.menu)
    }
}

struct ComposeQuotePolicyPicker: View {
    @Bindable var model: ComposeModel

    var body: some View {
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
        .pickerStyle(.menu)
    }
}
