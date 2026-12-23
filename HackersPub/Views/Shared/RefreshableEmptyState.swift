import SwiftUI

/// An empty list that can still be pulled to refresh.
struct RefreshableEmptyState<Header: View>: View {
    let title: String
    let systemImage: String
    let description: String
    let refresh: @MainActor () async -> Void
    /// Scrolls with the rest.
    @ViewBuilder let header: Header

    @State private var retryCount = 0

    var body: some View {
        ScrollView {
            header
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

extension RefreshableEmptyState where Header == EmptyView {
    init(
        title: String,
        systemImage: String,
        description: String,
        refresh: @escaping @MainActor () async -> Void
    ) {
        self.init(title: title, systemImage: systemImage, description: description, refresh: refresh) {
            EmptyView()
        }
    }
}
