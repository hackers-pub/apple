import SwiftUI

struct NewsModerationMenu: View {
    let setPenalty: (HackersPub.NewsPenalty) -> Void

    var body: some View {
        Menu {
            Button(
                NSLocalizedString("news.moderation.demote", comment: "Demote news story"),
                systemImage: "arrow.down.forward"
            ) {
                setPenalty(.demote)
            }

            Button(
                NSLocalizedString("news.moderation.bury", comment: "Bury news story"),
                systemImage: "arrow.down.to.line",
                role: .destructive
            ) {
                setPenalty(.bury)
            }

            Button(
                NSLocalizedString("news.moderation.clear", comment: "Clear news moderation penalty"),
                systemImage: "xmark.circle"
            ) {
                setPenalty(.none)
            }
        } label: {
            Label(NSLocalizedString("news.moderation.title", comment: "Moderate news story"), systemImage: "ellipsis")
                .labelStyle(.iconOnly)
                .minimumHitTarget()
        }
    }
}
