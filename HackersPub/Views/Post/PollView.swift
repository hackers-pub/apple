import SwiftUI

/// The poll of a post: its results so far and, while the viewer can vote, the choices.
struct PollView: View {
    let entry: PostInteractionEntry
    let authorHandle: String
    var actions: PostActionCoordinator = .shared

    var body: some View {
        if let poll = entry.poll {
            PollBallot(poll: poll, questionID: entry.postID, authorHandle: authorHandle, actions: actions)
                // Choices never carry over to another poll.
                .id(entry.postID)
        }
    }
}

private struct PollBallot: View {
    let poll: PollSnapshot
    let questionID: String
    let authorHandle: String
    let actions: PostActionCoordinator

    @Environment(AuthManager.self) private var authManager
    @Environment(\.postInteractionStore) private var store
    @State private var model = PollVoteModel()

    var body: some View {
        let isClosed = poll.isClosed()
        let canVote = authManager.isAuthenticated && !isClosed && !poll.viewerHasVoted

        VStack(alignment: .leading, spacing: 8) {
            if canVote {
                Text(poll.multiple ? PollL10n.chooseMultiple : PollL10n.chooseOne)
                    .font(.subheadline)
                    .foregroundStyle(.secondaryText)
            }

            ForEach(poll.options) { option in
                PollOptionRow(
                    option: option,
                    share: poll.share(of: option),
                    allowsMultiple: poll.multiple,
                    isSelected: canVote ? model.selection.contains(option.index) : nil
                ) {
                    model.choose(option.index, allowsMultiple: poll.multiple)
                }
                .disabled(canVote && !model.acceptsChoices)
            }

            if canVote {
                PollVoteControls(model: model, vote: vote, refresh: refresh)
            }

            Text(status(isClosed: isClosed))
                .font(.footnote)
                .foregroundStyle(.secondaryText)

            if !authManager.isAuthenticated, !isClosed {
                Text(PollL10n.signInToVote)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func status(isClosed: Bool) -> String {
        let isOwn = authManager.accountIdentity?.handle.caseInsensitiveCompare(authorHandle) == .orderedSame
        return [
            isOwn ? PollL10n.yourPoll : nil,
            PollL10n.voters(poll.voters),
            PollL10n.end(poll.ends, isClosed: isClosed)
        ]
        .compactMap(\.self)
        .joined(separator: " · ")
    }

    private func vote() {
        // Ties the vote to the account that is signed in now.
        Task.immediate {
            await model.vote(questionID: questionID, actions: actions)
        }
    }

    private func refresh() {
        Task {
            await model.refresh(questionID: questionID, store: store)
        }
    }
}
