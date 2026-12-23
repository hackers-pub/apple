import SwiftUI

struct ArticlePhotoDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var attachment: ArticlePhotoAttachment

    var body: some View {
        NavigationStack {
            PhotoAltTextForm(image: attachment.image, alt: $attachment.alt) {}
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
