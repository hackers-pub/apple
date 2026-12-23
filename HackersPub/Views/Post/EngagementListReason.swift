import SwiftUI

/// Fills an engagement list that has no entries yet. If the viewer got the list because the action itself is
/// not allowed, the reason comes first.
struct EngagementListPlaceholder<Item: Sendable>: View {
    let state: EngagementListSheetState<Item>
    let title: String
    let systemImage: String
    let restriction: String?

    var body: some View {
        Group {
            if !state.items.isEmpty || state.initialErrorMessage != nil {
                EmptyView()
            } else if state.isLoadingInitial || !state.hasAttemptedInitialLoad {
                ProgressView()
            } else if let restriction {
                ContentUnavailableView(restriction, systemImage: "lock", description: Text(title))
            } else {
                ContentUnavailableView(title, systemImage: systemImage)
            }
        }
        // The list below still has to react to pulling.
        .allowsHitTesting(false)
    }
}

/// Says above the entries why the viewer cannot add one.
struct EngagementListReason: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "lock")
            .font(.footnote)
            .foregroundStyle(.secondaryText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
    }
}
