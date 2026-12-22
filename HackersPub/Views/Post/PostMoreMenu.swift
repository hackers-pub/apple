import SwiftUI

/// What the More menu offers besides the actions that did not fit in the bar.
struct PostMenuContent: Equatable {
    var shareURL: URL?
    var report: PostReportTargets?
    /// `nil` when the viewer cannot delete the post.
    var deleteTitle: String?

    var isEmpty: Bool {
        shareURL == nil && report == nil && deleteTitle == nil
    }
}

/// The overflow ("...") menu of a post.
struct PostMoreMenu: View {
    enum Command {
        case delete
        case report(ReportContentTarget)
    }

    let content: PostMenuContent
    /// Actions that did not fit in the bar.
    let overflow: [EngagementAction]
    let isDeleting: Bool
    let perform: (EngagementAction.Kind, EngagementGesture) -> Void
    let run: (Command) -> Void

    var body: some View {
        Menu {
            Section {
                ForEach(overflow) { action in
                    item(action.primary, of: action.kind, gesture: .tap, note: action.restriction)
                    if let alternate = action.alternate {
                        item(alternate, of: action.kind, gesture: .longPress)
                    }
                }
                if let shareURL = content.shareURL {
                    ShareLink(item: shareURL) {
                        Label(PostL10n.shareLinkAction, systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("post.action.shareLink")
                }
            }

            if let report = content.report {
                Section {
                    Button(ReportL10n.reportPostAction, systemImage: "flag") {
                        run(.report(report.post))
                    }
                    .accessibilityIdentifier("post.action.report")

                    Button(ReportL10n.reportActorAction, systemImage: "person.crop.circle.badge.exclamationmark") {
                        run(.report(report.author))
                    }
                    .accessibilityIdentifier("post.action.reportAuthor")
                }
            }

            if let deleteTitle = content.deleteTitle {
                Section {
                    Button(deleteTitle, systemImage: "trash", role: .destructive) {
                        run(.delete)
                    }
                    .disabled(isDeleting)
                    .accessibilityIdentifier("post.action.delete")
                }
            }
        } label: {
            Label(ReportL10n.moreActions, systemImage: "ellipsis")
                .labelStyle(.iconOnly)
                .opacity(isDeleting ? 0 : 1)
                .overlay {
                    if isDeleting {
                        ProgressView()
                    }
                }
                .minimumHitTarget()
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("post.moreActions")
    }

    private func item(
        _ item: EngagementAction.Item,
        of kind: EngagementAction.Kind,
        gesture: EngagementGesture,
        note: String? = nil
    ) -> some View {
        Button {
            perform(kind, gesture)
        } label: {
            // A menu shows the second text as a subtitle.
            Text(item.title)
            if let note {
                Text(note)
            }
            Image(systemName: item.systemImage)
        }
    }
}
