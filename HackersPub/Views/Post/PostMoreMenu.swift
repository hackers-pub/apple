import SwiftUI

/// The overflow ("...") menu of a post.
struct PostMoreMenu: View {
    let report: PostReportTargets
    @State private var activeTarget: ReportContentTarget?

    var body: some View {
        Menu {
            Button(ReportL10n.reportPostAction, systemImage: "flag") {
                activeTarget = report.post
            }
            .accessibilityIdentifier("post.action.report")

            Button(ReportL10n.reportActorAction, systemImage: "person.crop.circle.badge.exclamationmark") {
                activeTarget = report.author
            }
            .accessibilityIdentifier("post.action.reportAuthor")
        } label: {
            Label(ReportL10n.moreActions, systemImage: "ellipsis")
                .labelStyle(.iconOnly)
                .frame(minWidth: 24, minHeight: 24)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("post.moreActions")
        .sheet(item: $activeTarget) { target in
            ReportContentSheet(target: target)
        }
    }
}
