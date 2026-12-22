import PhotosUI
import SwiftUI

struct ArticlePhotoAttachmentEditorTarget: Identifiable {
    let id: ArticlePhotoAttachment.ID
}

struct ArticlePhotoAttachmentEditor: View {
    @Binding var attachments: [ArticlePhotoAttachment]
    let isLoading: Bool
    let isUploading: Bool
    let canAttachMedia: Bool
    let requiresTitle: Bool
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
                if isLoading || isUploading {
                    ProgressView()
                        .controlSize(.small)
                }
                PhotosPicker(
                    selection: $selectedItems,
                    maxSelectionCount: max(1, remainingPhotoCapacity),
                    matching: .images
                ) {
                    Image(systemName: "photo.badge.plus")
                }
                .accessibilityLabel(NSLocalizedString("article.photos.add", comment: "Add article photos button"))
                .disabled(!canAttachMedia || isLoading || isUploading || remainingPhotoCapacity == 0)
            }

            if requiresTitle {
                Text(NSLocalizedString("article.photos.titleRequired", comment: "Article title required before adding photos"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if !attachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach($attachments) { $attachment in
                            ArticlePendingPhotoView(
                                attachment: $attachment,
                                onEdit: {
                                    onEdit(attachment.id)
                                },
                                onDelete: {
                                    onRemove(attachment.id)
                                }
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }

                Button {
                    onUpload()
                } label: {
                    if isUploading {
                        ProgressView()
                    } else {
                        Label(NSLocalizedString("article.photos.insert", comment: "Insert uploaded article photos button"), systemImage: "text.badge.plus")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(!canAttachMedia || isLoading || isUploading)
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

private struct ArticlePendingPhotoView: View {
    @Binding var attachment: ArticlePhotoAttachment
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                Image(uiImage: attachment.image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 156, height: 132)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .clipped()

                Button(action: onDelete) {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.62))
                        .font(.title3)
                }
                .buttonStyle(.plain)
                .padding(6)
                .accessibilityLabel(NSLocalizedString("compose.photos.delete", comment: "Delete photo button"))
            }

            Button(action: onEdit) {
                HStack(spacing: 6) {
                    SwiftUI.Image(systemName: attachment.alt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "text.badge.plus" : "checkmark.circle.fill")
                        .foregroundStyle(attachment.alt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? SwiftUI.Color.secondary : SwiftUI.Color.green)
                    Text(
                        attachment.alt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? NSLocalizedString("compose.photos.alt.add", comment: "Add alt text")
                            : attachment.alt
                    )
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .font(.caption)
                .foregroundStyle(.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color(.tertiarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .frame(width: 176, alignment: .leading)
        .background(Color(.systemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
