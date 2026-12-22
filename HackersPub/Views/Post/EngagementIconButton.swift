import SwiftUI

/// A bar button without a count.
struct EngagementIconButton: View {
    let title: String
    let systemImage: String
    let tint: Color
    let isLoading: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isLoading {
                ProgressView()
                    .scaleEffect(0.7)
            } else {
                Image(systemName: systemImage)
            }
        }
        .buttonStyle(.borderless)
        .foregroundStyle(tint)
        .accessibilityLabel(title)
    }
}
