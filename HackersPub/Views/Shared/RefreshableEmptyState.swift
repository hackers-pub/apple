import SwiftUI

/// An empty list that can still be pulled to refresh.
struct RefreshableEmptyState: View {
    let title: String
    let systemImage: String
    let description: String
    let refresh: @MainActor () async -> Void

    @State private var retryCount = 0

    var body: some View {
        ScrollView {
            ContentUnavailableView {
                Label(title, systemImage: systemImage)
            } description: {
                Text(description)
            } actions: {
                Button(action: retry) {
                    Text(NSLocalizedString("common.retry", comment: "Retry button"))
                        .minimumHitTarget()
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 48)
        }
        .refreshable {
            await refresh()
        }
        .task(id: retryCount) {
            guard retryCount > 0 else { return }
            await refresh()
        }
    }

    private func retry() {
        retryCount += 1
    }
}
