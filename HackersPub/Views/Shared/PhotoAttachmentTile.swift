import SwiftUI

/// A photo that was chosen in a composer. Tapping it opens its alt text, and a badge says whether there is one.
struct PhotoAttachmentTile: View {
    enum AltState {
        case missing, needsReview, written
    }

    let image: UIImage
    let alt: String
    let altState: AltState
    let onEdit: () -> Void
    let onDelete: () -> Void

    private static let side: CGFloat = 120

    private var title: String {
        switch altState {
        case .missing: NSLocalizedString("compose.photos.alt.add", comment: "Add alt text")
        case .needsReview: NSLocalizedString("compose.photos.alt.review", comment: "Generated alt text needs a check")
        case .written: alt
        }
    }

    private var badgeSymbol: String {
        switch altState {
        case .missing: "plus"
        case .needsReview: "exclamationmark"
        case .written: "checkmark"
        }
    }

    var body: some View {
        Button(action: onEdit) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: Self.side, height: Self.side)
                .overlay(alignment: .bottomLeading) { badge }
                .clipShape(.rect(cornerRadius: 12))
                .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .overlay(alignment: .topTrailing) {
            PhotoDeleteButton(action: onDelete)
        }
    }

    private var badge: some View {
        HStack(spacing: 3) {
            Image(systemName: badgeSymbol)
            Text(verbatim: "ALT")
        }
        .font(.caption2.bold())
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(.black.opacity(0.65), in: .capsule)
        .padding(6)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

struct PhotoDeleteButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .black.opacity(0.65))
                .font(.title3)
                .minimumHitTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(NSLocalizedString("compose.photos.delete", comment: "Delete photo button"))
    }
}
