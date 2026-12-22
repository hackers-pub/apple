import SwiftUI

struct ArticlePhotoDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var attachment: ArticlePhotoAttachment

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Image(uiImage: attachment.image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                }

                Section {
                    TextField(
                        NSLocalizedString("compose.photos.altPlaceholder", comment: "Photo alt text placeholder"),
                        text: $attachment.alt,
                        axis: .vertical
                    )
                    .lineLimit(3 ... 6)
                } footer: {
                    Text(NSLocalizedString("compose.photos.alt.footer", comment: "Alt text guidance"))
                }
            }
            .navigationTitle(NSLocalizedString("compose.photos.details", comment: "Photo details title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("settings.done", comment: "Done button")) {
                        dismiss()
                    }
                }
            }
        }
    }
}
