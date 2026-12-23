import SwiftUI

struct BlockedAccountsView: View {
    @State private var model: BlockedAccountsModel

    init(model: BlockedAccountsModel = BlockedAccountsModel()) {
        _model = State(initialValue: model)
    }

    var body: some View {
        List {
            ForEach(model.accounts) { account in
                BlockedAccountRow(account: account, relationship: model.relationship(of: account)) {
                    await model.unblock(account)
                }
            }
            if model.pages.loader.hasLoaded {
                // Its own section, so that the last account keeps the rounded corners.
                Section {
                    PagingFooter(loader: model.pages.loader)
                        .buttonStyle(.borderless)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
            }
        }
        .overlay { placeholder }
        .refreshable { await model.pages.refresh() }
        .task { await model.pages.loadIfNeeded() }
        .navigationTitle(NSLocalizedString("settings.blockedAccounts", comment: "Blocked accounts screen title"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(
            NSLocalizedString("settings.blockedAccounts.unblockFailed", comment: "Alert title: unblocking failed"),
            isPresented: hasFailure,
            presenting: model.failure
        ) { _ in
            Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {}
        } message: { failure in
            Text(failure.localizedDescription)
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if model.accounts.isEmpty {
            switch model.pages.loader.phase {
            case .loading:
                ProgressView()
            case let .failed(.first, error):
                LoadFailureView(message: error.localizedDescription, retry: model.pages.loader.retry)
            case .exhausted:
                ContentUnavailableView(
                    NSLocalizedString("settings.blockedAccounts.empty", comment: "Nobody is blocked"),
                    systemImage: "hand.raised"
                )
            case .idle, .failed, .paused:
                EmptyView()
            }
        }
    }

    private var hasFailure: Binding<Bool> {
        Binding {
            model.failure != nil
        } set: { isPresented in
            if !isPresented {
                model.failure = nil
            }
        }
    }
}

private struct BlockedAccountRow: View {
    let account: BlockedAccount
    let relationship: ActorRelationshipEntry
    let unblock: () async -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            HStack(spacing: 12) {
                ActorAvatar(url: account.avatarURL, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    CustomEmojiText(text: account.name, emoji: account.nameEmoji)
                    Text(account.handle)
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            Button {
                // Ties the action to the account that is signed in now.
                Task.immediate { await unblock() }
            } label: {
                Text(NSLocalizedString("profile.action.unblock", comment: "Unblock button"))
                    .minimumHitTarget()
            }
            .buttonStyle(.borderless)
            .disabled(relationship.isPerformingAction)
            .accessibilityLabel(String(
                format: NSLocalizedString("settings.blockedAccounts.unblock", comment: "Unblocks the account named %@"),
                account.name
            ))
        }
    }
}
