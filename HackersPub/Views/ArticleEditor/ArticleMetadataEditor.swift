import SwiftUI

struct ArticleMetadataEditor: View {
    @Binding var title: String
    @Binding var tags: [String]
    @Binding var tagInput: String
    /// Says why publishing is not possible yet.
    let showsTitleHint: Bool
    let onTitleChange: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField(NSLocalizedString("article.title", comment: "Article title"), text: $title)
                .font(.title3)
                .textInputAutocapitalization(.sentences)
                .onChange(of: title) { _, newValue in
                    onTitleChange(newValue)
                }

            if showsTitleHint {
                Text(NSLocalizedString("article.title.requiredToPublish", comment: "Publishing needs a title"))
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
            }

            Divider()

            ArticleTagEditor(tags: $tags, input: $tagInput)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}
