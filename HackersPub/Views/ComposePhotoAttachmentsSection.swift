import SwiftUI

struct ComposePhotoAttachmentsSection: View {
    let attachments: [PendingPhotoAttachment]
    let isLoading: Bool
    let isDisabled: Bool
    /// Low rows instead of tall cards, for screens with little height.
    let usesRows: Bool
    let onEdit: (PendingPhotoAttachment.ID) -> Void
    let onDelete: (PendingPhotoAttachment.ID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if usesRows {
                ForEach(attachments) { attachment in
                    ComposePhotoAttachmentRow(
                        attachment: attachment,
                        onEdit: { onEdit(attachment.id) },
                        onDelete: { onDelete(attachment.id) }
                    )
                }
                if isLoading {
                    ProgressView()
                }
            } else {
                HStack {
                    Label(
                        NSLocalizedString("compose.photos.title", comment: "Selected photos title"),
                        systemImage: "photo"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    Spacer()
                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                    }
                }

                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(attachments) { attachment in
                            ComposePhotoAttachmentCard(
                                attachment: attachment,
                                onEdit: { onEdit(attachment.id) },
                                onDelete: { onDelete(attachment.id) }
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
        }
        .disabled(isDisabled)
        .padding(.horizontal)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.06))
    }
}

private struct ComposePhotoAttachmentCard: View {
    let attachment: PendingPhotoAttachment
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(uiImage: attachment.image)
                .resizable()
                .scaledToFill()
                .frame(width: 156, height: 132)
                .clipShape(.rect(cornerRadius: 10))
                .overlay(alignment: .topTrailing) {
                    ComposePhotoDeleteButton(action: onDelete)
                }
            ComposePhotoAltButton(attachment: attachment, action: onEdit)
        }
        .padding(10)
        .frame(width: 176, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(.rect(cornerRadius: 12))
    }
}

private struct ComposePhotoAttachmentRow: View {
    let attachment: PendingPhotoAttachment
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(uiImage: attachment.image)
                .resizable()
                .scaledToFill()
                .frame(width: 44, height: 44)
                .clipShape(.rect(cornerRadius: 8))
            ComposePhotoAltButton(attachment: attachment, action: onEdit)
            ComposePhotoDeleteButton(action: onDelete)
        }
    }
}

private struct ComposePhotoDeleteButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .black.opacity(0.62))
                .font(.title3)
                .minimumHitTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(NSLocalizedString("compose.photos.delete", comment: "Delete photo button"))
    }
}

private struct ComposePhotoAltButton: View {
    let attachment: PendingPhotoAttachment
    let action: () -> Void

    private var isReady: Bool {
        attachment.hasAltText && !attachment.needsAltReview
    }

    private var title: String {
        if attachment.needsAltReview {
            return NSLocalizedString("compose.photos.alt.review", comment: "Generated alt text needs a check")
        }
        return attachment.hasAltText
            ? attachment.alt
            : NSLocalizedString("compose.photos.alt.add", comment: "Add alt text")
    }

    private var systemImage: String {
        if isReady { return "checkmark.circle.fill" }
        return attachment.needsAltReview ? "exclamationmark.circle" : "text.badge.plus"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .foregroundStyle(isReady ? Color.green : Color.secondary)
                Text(title)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(.caption)
            .foregroundStyle(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(Color(.tertiarySystemGroupedBackground))
            .clipShape(.rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}
