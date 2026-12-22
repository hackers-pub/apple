import SwiftUI

/// The Vote button, or what to do about a vote that did not go through.
struct PollVoteControls: View {
    let model: PollVoteModel
    let vote: () -> Void
    let refresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let failure = model.failure {
                Label(failure.message, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                if let error = model.refreshError {
                    Text(error.localizedDescription)
                        .font(.footnote)
                        .foregroundStyle(.secondaryText)
                }
            }

            if model.failure?.needsRefresh == true {
                Button(action: refresh) {
                    PollButtonLabel(title: PollL10n.refresh, isBusy: model.isRefreshing)
                }
                .buttonStyle(.bordered)
                .disabled(model.isRefreshing)
            } else {
                Button(action: vote) {
                    PollButtonLabel(title: PollL10n.vote, isBusy: model.isVoting)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.canSubmit)
                .accessibilityHint(PollL10n.voteIsFinal)

                Text(PollL10n.voteIsFinal)
                    .font(.footnote)
                    .foregroundStyle(.secondaryText)
                    .accessibilityHidden(true)
            }
        }
        .controlSize(.large)
    }
}

private struct PollButtonLabel: View {
    let title: String
    let isBusy: Bool

    var body: some View {
        Text(title)
            .opacity(isBusy ? 0 : 1)
            .overlay {
                if isBusy {
                    ProgressView()
                }
            }
    }
}
