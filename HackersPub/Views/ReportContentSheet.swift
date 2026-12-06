import SwiftUI

enum ReportL10n {
    static let moreActions = localized("report.moreActions", "More actions")
    static let reportPostAction = localized("report.post.action", "Report post menu item")
    static let postTitle = localized("report.post.title", "Report post sheet title")
    static let postDescription = localized("report.post.description", "Report post explanation")
    static let reportActorAction = localized("report.actor.action", "Report user menu item")
    static let actorTitle = localized("report.actor.title", "Report user sheet title")
    static let actorDescription = localized("report.actor.description", "Report user explanation")
    static let reasonLabel = localized("report.reason.label", "Report reason field label")
    static let forwardDescription = localized("report.forward.description", "Forward report explanation")
    static let confidentiality = localized("report.confidentiality", "Reporter confidentiality note")
    static let submit = localized("report.submit", "Submit report button")
    static let cancel = localized("common.cancel", "Cancel button")
    static let ok = localized("compose.error.ok", "OK button")
    static let retry = localized("common.retry", "Retry button")
    static let selfUnavailable = localized("report.self.unavailable", "Cannot report yourself")
    static let submittedTitle = localized("report.result.submitted.title", "Report submitted title")
    static let submittedMessage = localized("report.result.submitted.message", "Report submitted message")
    static let duplicateTitle = localized("report.result.duplicate.title", "Already reported title")
    static let duplicateMessage = localized("report.result.duplicate.message", "Already reported message")
    static let failedTitle = localized("report.result.failed.title", "Report failed title")
    static let failedMessage = localized("report.result.failed.message", "Report failed message")
    static let invalidReasonMessage = localized("report.result.invalidReason.message", "Invalid report reason message")
    static let targetUnavailableMessage = localized("report.result.targetUnavailable.message", "Report target unavailable message")
    static let notAuthenticatedMessage = localized("report.result.notAuthenticated.message", "Report session expired message")
    static let discardTitle = localized("report.discard.title", "Discard report confirmation title")
    static let discardAction = localized("report.discard.action", "Discard report button")
    static let keepEditingAction = localized("report.discard.keepEditing", "Keep editing report button")

    static func forwardTitle(host: String) -> String {
        String(format: localized("report.forward.title", "Forward report toggle"), host)
    }

    static func tooShort(minimum: Int) -> String {
        String(format: localized("report.reason.tooShort", "Report reason too short"), minimum)
    }

    static func tooLong(maximum: Int) -> String {
        String(format: localized("report.reason.tooLong", "Report reason too long"), maximum)
    }

    static func count(_ count: Int, maximum: Int) -> String {
        String(format: localized("report.reason.count", "Report reason length counter"), count, maximum)
    }

    private static func localized(_ key: String, _ comment: String) -> String {
        NSLocalizedString(key, comment: comment)
    }
}

/// The host part of a fediverse handle such as `@user@example.com`.
func reportHandleHost(_ handle: String) -> String {
    let parts = handle.split(separator: "@", omittingEmptySubsequences: true)
    guard parts.count >= 2, let host = parts.last else { return handle }
    return String(host)
}

/// An overflow ("...") menu for a post row with the report actions.  Only
/// shown to signed-in viewers for posts they did not write; for a repost,
/// callers pass the original post and its author, since reporting the
/// boost wrapper would file the report against the booster instead.
struct PostReportMenu: View {
    let postTarget: ReportContentTarget
    let authorTarget: ReportContentTarget
    @State private var activeTarget: ReportContentTarget?

    var body: some View {
        Menu {
            Button {
                activeTarget = postTarget
            } label: {
                Label(ReportL10n.reportPostAction, systemImage: "flag")
            }
            .accessibilityIdentifier("post.action.report")

            Button {
                activeTarget = authorTarget
            } label: {
                Label(
                    ReportL10n.reportActorAction,
                    systemImage: "person.crop.circle.badge.exclamationmark"
                )
            }
            .accessibilityIdentifier("post.action.reportAuthor")
        } label: {
            Label(ReportL10n.moreActions, systemImage: "ellipsis")
                .labelStyle(.iconOnly)
                .frame(minWidth: 24, minHeight: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("post.moreActions")
        .sheet(item: $activeTarget) { target in
            ReportContentSheet(target: target)
        }
    }
}

struct ReportContentSheet: View {
    let target: ReportContentTarget
    var dispatcher: ContentReportDispatcher = .live

    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var forwardToRemote = false
    @State private var details: ReportTargetDetails?
    @State private var isSubmitting = false
    @State private var outcome: ReportContentOutcome?
    @State private var showingDiscardConfirmation = false
    @FocusState private var isReasonFocused: Bool

    private var validity: ReportReasonPolicy.Validity {
        ReportReasonPolicy.validity(of: reason)
    }

    private var reasonLength: Int {
        ReportReasonPolicy.length(of: reason)
    }

    private var isRemote: Bool {
        details?.isRemote == true
    }

    private var isSelfTarget: Bool {
        details?.isViewer == true
    }

    private var hasDraft: Bool {
        !ReportReasonPolicy.normalized(reason).isEmpty
    }

    private var canSubmit: Bool {
        validity == .valid && !isSubmitting && !isSelfTarget
    }

    private var title: String {
        switch target.kind {
        case .post:
            return ReportL10n.postTitle
        case .actor:
            return ReportL10n.actorTitle
        }
    }

    private var explanation: String {
        switch target.kind {
        case .post:
            return ReportL10n.postDescription
        case .actor:
            return ReportL10n.actorDescription
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(explanation)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Section {
                    TextEditor(text: $reason)
                        .frame(minHeight: 140)
                        .focused($isReasonFocused)
                        .disabled(isSubmitting)
                        .accessibilityLabel(ReportL10n.reasonLabel)
                        .accessibilityIdentifier("report.reason")
                } header: {
                    Text(ReportL10n.reasonLabel)
                } footer: {
                    reasonFooter
                }

                if isRemote {
                    Section {
                        Toggle(
                            ReportL10n.forwardTitle(host: reportHandleHost(target.handle)),
                            isOn: $forwardToRemote
                        )
                        .disabled(isSubmitting)
                        .accessibilityIdentifier("report.forward")
                    } footer: {
                        Text(ReportL10n.forwardDescription)
                    }
                }

                Section {
                    Text(ReportL10n.confidentiality)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ReportL10n.cancel) {
                        requestDismiss()
                    }
                    .disabled(isSubmitting)
                    .accessibilityIdentifier("report.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSubmitting {
                        ProgressView()
                    } else {
                        Button(ReportL10n.submit) {
                            submit()
                        }
                        .disabled(!canSubmit)
                        .accessibilityIdentifier("report.submit")
                    }
                }
            }
            .confirmationDialog(
                ReportL10n.discardTitle,
                isPresented: $showingDiscardConfirmation,
                titleVisibility: .visible
            ) {
                Button(ReportL10n.discardAction, role: .destructive) {
                    dismiss()
                }
                Button(ReportL10n.keepEditingAction, role: .cancel) {}
            }
            .alert(
                alertTitle,
                isPresented: Binding(
                    get: { outcome != nil },
                    set: { isPresented in
                        if !isPresented {
                            outcome = nil
                        }
                    }
                ),
                presenting: outcome
            ) { presentedOutcome in
                if presentedOutcome == .failed {
                    Button(ReportL10n.retry) {
                        outcome = nil
                        submit()
                    }
                }
                Button(ReportL10n.ok, role: .cancel) {
                    let shouldClose = closesSheet(presentedOutcome)
                    outcome = nil
                    if shouldClose {
                        dismiss()
                    }
                }
            } message: { presentedOutcome in
                Text(alertMessage(for: presentedOutcome))
            }
        }
        .interactiveDismissDisabled(isSubmitting || hasDraft)
        .accessibilityIdentifier("report.sheet")
        .task {
            isReasonFocused = true
            details = await dispatcher.loadDetails(for: target)
        }
    }

    @ViewBuilder
    private var reasonFooter: some View {
        VStack(alignment: .leading, spacing: 4) {
            if isSelfTarget {
                Text(ReportL10n.selfUnavailable)
                    .foregroundStyle(.red)
            }
            switch validity {
            case .tooLong:
                Text(ReportL10n.tooLong(maximum: ReportReasonPolicy.maximumLength))
                    .foregroundStyle(.red)
            case .tooShort where hasDraft:
                Text(ReportL10n.tooShort(minimum: ReportReasonPolicy.minimumLength))
                    .foregroundStyle(.red)
            case .tooShort, .valid:
                EmptyView()
            }
            Text(ReportL10n.count(reasonLength, maximum: ReportReasonPolicy.maximumLength))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("report.reason.count")
        }
    }

    private var alertTitle: String {
        switch outcome {
        case .submitted:
            return ReportL10n.submittedTitle
        case .alreadyReported:
            return ReportL10n.duplicateTitle
        default:
            return ReportL10n.failedTitle
        }
    }

    private func alertMessage(for outcome: ReportContentOutcome) -> String {
        switch outcome {
        case .submitted:
            return ReportL10n.submittedMessage
        case .alreadyReported:
            return ReportL10n.duplicateMessage
        case .invalidReason:
            return ReportL10n.invalidReasonMessage
        case .targetUnavailable:
            return ReportL10n.targetUnavailableMessage
        case .notAuthenticated:
            return ReportL10n.notAuthenticatedMessage
        case .failed:
            return ReportL10n.failedMessage
        }
    }

    private func closesSheet(_ outcome: ReportContentOutcome) -> Bool {
        switch outcome {
        case .submitted, .alreadyReported, .targetUnavailable:
            return true
        case .invalidReason, .notAuthenticated, .failed:
            return false
        }
    }

    private func requestDismiss() {
        if hasDraft {
            showingDiscardConfirmation = true
        } else {
            dismiss()
        }
    }

    private func submit() {
        guard canSubmit else { return }
        isSubmitting = true
        isReasonFocused = false
        Task { @MainActor in
            let result = await dispatcher.submit(
                target: target,
                reason: reason,
                forwardToRemote: forwardToRemote,
                isRemote: isRemote
            )
            isSubmitting = false
            outcome = result
        }
    }
}
