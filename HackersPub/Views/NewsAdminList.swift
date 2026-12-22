import SwiftUI

struct NewsAdminList: View {
    @Bindable var model: NewsAdminModel
    let load: () -> Void

    var body: some View {
        List {
            if let message = model.loadState.refreshErrorMessage {
                Section {
                    Text(message)
                        .foregroundStyle(.red)
                    Button(NSLocalizedString("common.retry", comment: "Retry button"), action: load)
                }
            }

            scores
            newPattern
            excludedPatterns
            penalizedStories
        }
        .refreshable {
            await model.load()
        }
    }

    private var scores: some View {
        Section {
            if let status = model.status {
                LabeledContent(
                    NSLocalizedString("news.admin.scoredLinks", comment: "Scored links label"),
                    value: status.scoredLinkCount,
                    format: .number
                )

                LabeledContent(NSLocalizedString("news.admin.lastRecomputed", comment: "Last recomputed label")) {
                    if let lastRecomputedAt = status.lastRecomputedAt {
                        Text(DateFormatHelper.relativeTime(from: lastRecomputedAt))
                    } else {
                        Text(NSLocalizedString("news.admin.never", comment: "Never recomputed"))
                    }
                }
            } else {
                Text(NSLocalizedString("news.admin.notAvailable", comment: "News admin unavailable"))
                    .foregroundStyle(.secondaryText)
            }

            Button {
                Task {
                    await model.recomputeScores()
                }
            } label: {
                if model.isRecomputing {
                    ProgressView()
                } else {
                    Label(
                        NSLocalizedString("news.admin.recompute", comment: "Recompute news scores"),
                        systemImage: "arrow.clockwise"
                    )
                }
            }
            .disabled(model.isRecomputing)
        } header: {
            Text(NSLocalizedString("news.admin.scores", comment: "News scores section"))
        } footer: {
            Text(NSLocalizedString("news.admin.recompute.description", comment: "Recompute news scores description"))
        }
    }

    private var newPattern: some View {
        Section {
            TextField(
                NSLocalizedString("news.admin.pattern", comment: "News excluded pattern field"),
                text: $model.patternInput
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.URL)

            TextField(NSLocalizedString("news.admin.note", comment: "News excluded note field"), text: $model.noteInput)

            Button {
                Task {
                    await model.addPattern()
                }
            } label: {
                if model.isAddingPattern {
                    ProgressView()
                } else {
                    Label(NSLocalizedString("news.admin.addPattern", comment: "Add news excluded pattern"), systemImage: "plus")
                }
            }
            .disabled(model.isAddingPattern || model.patternInput.nilIfBlank == nil)
        } header: {
            Text(NSLocalizedString("news.admin.excludedPatterns", comment: "Excluded patterns section"))
        } footer: {
            Text(NSLocalizedString("news.admin.excludedPatterns.description", comment: "Excluded patterns description"))
        }
    }

    private var excludedPatterns: some View {
        Section {
            if model.excludedPatterns.isEmpty {
                Text(NSLocalizedString("news.admin.noPatterns", comment: "No excluded patterns"))
                    .foregroundStyle(.secondaryText)
            }
            ForEach(model.excludedPatterns, id: \.id) { pattern in
                VStack(alignment: .leading, spacing: 4) {
                    Text(pattern.pattern)
                        .font(.callout.monospaced())
                    if let note = pattern.note?.nilIfBlank {
                        Text(note)
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                    Text(DateFormatHelper.relativeTime(from: pattern.created))
                        .font(.caption)
                        .foregroundStyle(.secondaryText)
                }
                .swipeActions {
                    Button(
                        NSLocalizedString("common.delete", comment: "Delete button"),
                        systemImage: "trash",
                        role: .destructive
                    ) {
                        Task {
                            await model.removePattern(id: pattern.id)
                        }
                    }
                }
            }
        }
    }

    private var penalizedStories: some View {
        Section {
            if model.penalizedStories.isEmpty {
                Text(NSLocalizedString("news.admin.noPenalizedStories", comment: "No penalized stories"))
                    .foregroundStyle(.secondaryText)
            }
            ForEach(model.penalizedStories, id: \.id) { story in
                NavigationLink(value: NavigationDestination.newsStory(id: story.uuid)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(story.title?.nilIfBlank ?? NewsURL.host(from: story.url))
                            .font(.headline)
                            .lineLimit(2)

                        Text(subtitle(of: story))
                            .font(.caption)
                            .foregroundStyle(.secondaryText)
                    }
                }
                .swipeActions {
                    Button(
                        NSLocalizedString("news.admin.clearPenalty", comment: "Clear news penalty"),
                        systemImage: "xmark.circle"
                    ) {
                        Task {
                            await model.clearPenalty(storyID: story.uuid)
                        }
                    }
                }
            }
        } header: {
            Text(NSLocalizedString("news.admin.penalizedStories", comment: "Penalized stories section"))
        } footer: {
            Text(NSLocalizedString("news.admin.penalizedStories.description", comment: "Penalized stories description"))
        }
    }

    private func subtitle(of story: NewsAdminModel.AdminData.NewsPenalizedStory) -> String {
        let host = NewsURL.host(from: story.url)
        guard let penalty = story.penalty?.value else { return host }
        return "\(host) · \(title(for: penalty))"
    }

    private func title(for penalty: HackersPub.NewsPenalty) -> String {
        switch penalty {
        case .bury:
            NSLocalizedString("news.penalty.bury", comment: "Bury penalty")
        case .demote:
            NSLocalizedString("news.penalty.demote", comment: "Demote penalty")
        case .none:
            NSLocalizedString("news.penalty.none", comment: "No penalty")
        }
    }
}
