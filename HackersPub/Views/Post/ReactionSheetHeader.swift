import SwiftUI

struct ReactionSheetHeader: View {
    let close: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(ReactionL10n.title)
                .font(.headline)

            Spacer()

            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 30, height: 30)
                    .background(.ultraThinMaterial)
                    .clipShape(.circle)
                    .overlay {
                        Circle()
                            .stroke(Color.white.opacity(0.28), lineWidth: 0.7)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(ReactionL10n.close)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }
}
