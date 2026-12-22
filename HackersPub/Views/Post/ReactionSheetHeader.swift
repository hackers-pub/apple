import SwiftUI

struct ReactionSheetHeader: View {
    let close: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(ReactionL10n.title)
                .font(.headline)

            Spacer()

            Button(action: close) {
                Label(ReactionL10n.close, systemImage: "xmark")
                    .labelStyle(.iconOnly)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(8)
                    .background(.ultraThinMaterial, in: .circle)
                    .overlay {
                        Circle()
                            .stroke(Color.white.opacity(0.28), lineWidth: 0.7)
                    }
                    .minimumHitTarget()
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }
}
