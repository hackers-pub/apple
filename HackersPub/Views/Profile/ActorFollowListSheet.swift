import SwiftUI

/// The people who follow an actor, or whom the actor follows.
struct ActorFollowListSheet: View {
    @State private var model: ActorFollowListModel
    @Environment(\.dismiss) private var dismiss
    @Environment(NavigationCoordinator.self) private var navigationCoordinator

    init(kind: ActorFollowListKind, actorID: String, isViewer: Bool) {
        _model = State(initialValue: ActorFollowListModel(kind: kind, actorID: actorID, isViewer: isViewer))
    }

    var body: some View {
        NavigationStack {
            ActorFollowList(model: model, open: open)
                .navigationTitle(model.kind.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(
                            NSLocalizedString("common.close", comment: "Close button"),
                            systemImage: "xmark",
                            action: close
                        )
                    }
                }
        }
        .task {
            await model.people.loadIfNeeded()
        }
    }

    private func open(handle: String) {
        dismiss()
        navigationCoordinator.navigateToProfile(handle: handle)
    }

    private func close() {
        dismiss()
    }
}

struct ActorFollowList: View {
    let model: ActorFollowListModel
    let open: (_ handle: String) -> Void

    private var loader: PagedLoader<String> {
        model.people.loader
    }

    var body: some View {
        let people = model.visiblePeople
        if people.isEmpty, case let .failed(.first, error) = loader.phase {
            LoadFailureView(message: error.localizedDescription, retry: loader.retry)
        } else if people.isEmpty, loader.phase == .exhausted {
            ContentUnavailableView(model.kind.emptyTitle, systemImage: "person.2")
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    if !loader.hasLoaded {
                        ProgressView()
                            .padding()
                    } else if let error = loader.refreshError {
                        RefreshErrorBanner(error: error, retry: refresh)
                    }

                    ForEach(people, id: \.actor.id) { person in
                        VStack(spacing: 0) {
                            Button {
                                open(person.actor.handle)
                            } label: {
                                ActorFollowRowView(person: person)
                            }
                            .buttonStyle(.plain)
                            Divider()
                        }
                    }

                    PagingFooter(loader: loader)
                }
                .readableFeedWidth()
            }
            .refreshable {
                await model.people.refresh()
            }
        }
    }

    private func refresh() {
        Task {
            await model.people.refresh()
        }
    }
}

private struct ActorFollowRowView: View {
    let person: ActorFollowRow

    var body: some View {
        // Side by side when it fits, stacked for long names and large text.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                row
                Spacer(minLength: 0)
                tag
            }
            VStack(alignment: .leading, spacing: 4) {
                row
                tag
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
    }

    private var row: some View {
        ActorRow(
            name: person.actor.name,
            handle: person.actor.handle,
            avatarUrl: person.actor.avatarUrl,
            avatarSize: 44,
            nameWeight: .semibold
        )
    }

    @ViewBuilder
    private var tag: some View {
        if person.isRequested {
            ActorRelationshipTag(
                title: NSLocalizedString("profile.tag.requested", comment: "Follow request awaits approval"),
                color: .secondaryText
            )
        }
    }
}
