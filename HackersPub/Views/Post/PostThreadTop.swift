import SwiftUI

/// The top of a thread. When it comes on screen, it asks for the posts above.
struct PostThreadTop: View {
    let model: PostDetailModel

    var body: some View {
        let loader = model.ancestorLoader

        VStack(spacing: 4) {
            switch loader.phase {
            case let .failed(request, error) where request != .first || !loader.hasLoaded:
                Text(error.localizedDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .multilineTextAlignment(.center)
                Button(action: loader.retry) {
                    Text(PostL10n.retry)
                        .minimumHitTarget()
                }
            case .loading(.after):
                ProgressView()
                    .accessibilityLabel(PostL10n.loadingEarlierPosts)
            default:
                Color.clear
                    .frame(height: 1)
                    .accessibilityHidden(true)
            }
        }
        // One height while there are more posts, so that progress moves nothing.
        .frame(maxWidth: .infinity, minHeight: model.hasMoreAncestors ? 44 : 1)
        .onScrollVisibilityChange(threshold: 0.01) { isVisible in
            if isVisible {
                model.loadAncestors()
            }
        }
    }
}
