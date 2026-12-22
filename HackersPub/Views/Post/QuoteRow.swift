import SwiftUI

/// A post in the list of quotes. The whole row opens the post; its own controls
/// do not react.
struct QuoteRow: View {
    let quote: PostEngagementSheetLoader.Quote
    let open: () -> Void

    var body: some View {
        PostView(
            post: quote,
            disableNavigation: true,
            contentRenderMode: .lightweightText
        )
        .allowsHitTesting(false)
        .padding(.horizontal)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            Button(action: open) {
                Color.clear
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(PostL10n.openAction)
        }
    }
}
