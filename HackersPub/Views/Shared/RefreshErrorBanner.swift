import SwiftUI

/// Tells at the top of a feed that its rows could not be refreshed.
struct RefreshErrorBanner: View {
    private let text: String
    private let retry: () -> Void

    init(message: String, retry: @escaping () -> Void) {
        text = message
        self.retry = retry
    }

    init(error: UserFacingError, retry: @escaping () -> Void) {
        self.init(message: error.localizedDescription, retry: retry)
    }

    var body: some View {
        // Side by side when the text fits, stacked for large text sizes.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                message
                    .lineLimit(1)
                Spacer(minLength: 0)
                retryButton
            }
            VStack(alignment: .leading, spacing: 0) {
                message
                retryButton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal)
        .padding(.vertical, 4)
        .background(Color(.secondarySystemBackground))
        .accessibilityElement(children: .contain)
    }

    private var message: some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.subheadline)
    }

    private var retryButton: some View {
        Button(action: retry) {
            Text(NSLocalizedString("common.retry", comment: "Retry button"))
                .minimumHitTarget()
        }
        .buttonStyle(.borderless)
    }
}
