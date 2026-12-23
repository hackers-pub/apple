import PhotosUI
import SwiftUI

struct ArticlePhotoAttachmentEditorTarget: Identifiable {
    let id: ArticlePhotoAttachment.ID
}

struct ArticlePhotoAttachmentEditor: View {
    let attachments: [ArticlePhotoAttachment]
    let isLoading: Bool
    let isUploading: Bool
    let canAttachMedia: Bool
    let remainingPhotoCapacity: Int
    @Binding var selectedItems: [PhotosPickerItem]
    let onRemove: (ArticlePhotoAttachment.ID) -> Void
    let onEdit: (ArticlePhotoAttachment.ID) -> Void
    let onUpload: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(NSLocalizedString("article.photos.title", comment: "Article photos section title"), systemImage: "photo")
                    .font(.headline)
                Spacer()
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                }
                PhotosPicker(
                    selection: $selectedItems,
                    maxSelectionCount: max(1, remainingPhotoCapacity),
                    matching: .images
                ) {
                    Label(
                        NSLocalizedString("article.photos.add", comment: "Add article photos button"),
                        systemImage: "photo.badge.plus"
                    )
                    .labelStyle(.iconOnly)
                    // The picker builds its label off the main actor, where `minimumHitTarget` is out of reach.
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
                }
                .disabled(!canAttachMedia || isLoading || isUploading || remainingPhotoCapacity == 0)
            }

            if !attachments.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(attachments) { attachment in
                            PhotoAttachmentTile(
                                image: attachment.image,
                                alt: attachment.alt,
                                altState: attachment.alt.nilIfBlank == nil ? .missing : .written,
                                onEdit: { onEdit(attachment.id) },
                                onDelete: { onRemove(attachment.id) }
                            )
                        }
                    }
                }
                .scrollIndicators(.hidden)

                Button(
                    NSLocalizedString("article.photos.insert", comment: "Insert uploaded article photos button"),
                    systemImage: "square.and.arrow.up",
                    action: onUpload
                )
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(.accentColor)
                .disabled(!canAttachMedia || isLoading || isUploading)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}
