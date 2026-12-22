import ApolloAPI
import Foundation
import Observation
import OSLog
import SwiftUI

private let composeLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "pub.hackers.HackersPub",
    category: "compose"
)

/// Loads the bytes of one picked photo, or `nil` when there are none.
typealias ComposePhotoLoader = @MainActor () async throws -> Data?

/// The state of one composer and the whole path from its text to a published note.
@MainActor
@Observable
final class ComposeModel {
    static let maximumPhotoAttachmentCount = 10

    let replyToPostId: String?
    let quotedPostId: String?
    let mentionSearch: ComposeMentionSearch

    var content: String
    var selectedTextRange: NSRange
    var isPreviewing = false
    var photoAttachments: [PendingPhotoAttachment] = []
    var presentation = ComposePresentationCoordinator()

    private(set) var quotedPost: ComposeServices.QuotedPost?
    private(set) var isLoadingQuotedPost = false
    private(set) var didFailToLoadQuotedPost = false
    private(set) var isLoadingReplyContext = true
    private(set) var replyContextErrorMessage: String?

    private var replyContext: ReplyContext?
    private var publishSettings: ComposePublishSettings
    private var dirtyState: ComposeDirtyState
    @ObservationIgnored private var replyContextRequestID = UUID()
    @ObservationIgnored private let submission = ComposeSubmissionCoordinator()
    @ObservationIgnored private let services: ComposeServices

    init(
        replyToPostId: String? = nil,
        quotedPostId: String? = nil,
        initialMentions: [String] = [],
        initialContent: String = "",
        services: ComposeServices = .live
    ) {
        self.replyToPostId = replyToPostId
        self.quotedPostId = quotedPostId
        self.services = services
        mentionSearch = ComposeMentionSearch(search: services.searchActors)

        let mentionPrefix = replyToPostId == nil && !initialMentions.isEmpty
            ? initialMentions.joined(separator: " ") + " "
            : ""
        let seededContent = mentionPrefix + initialContent
        content = seededContent
        selectedTextRange = NSRange(location: mentionPrefix.utf16.count, length: 0)
        dirtyState = ComposeDirtyState(initialContent: seededContent)
        publishSettings = ComposePublishSettings(
            language: services.rememberedLanguage()
                ?? Locale.current.language.languageCode?.identifier
                ?? "en",
            visibility: .case(.public)
        )
    }
}

// MARK: - Derived state

extension ComposeModel {
    var isBusy: Bool {
        submission.isBusy
    }

    var isSubmitting: Bool {
        submission.isSubmitting
    }

    var isLoadingPhotos: Bool {
        submission.isLoadingPhotos
    }

    var isReplyContextResolved: Bool {
        replyToPostId == nil || resolvedReplyContext != nil
    }

    var isEditable: Bool {
        !isBusy && isReplyContextResolved
    }

    var canPost: Bool {
        isReplyContextResolved
            && (!content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !photoAttachments.isEmpty)
    }

    var remainingPhotoCapacity: Int {
        submission.remainingPhotoCapacity(
            currentAttachmentIDs: photoAttachmentIDs,
            maximumAttachmentCount: Self.maximumPhotoAttachmentCount
        )
    }

    var resolvedReplyContext: ReplyContext? {
        guard let replyToPostId, let replyContext, replyContext.postID == replyToPostId else { return nil }
        return replyContext
    }

    var isContentDirty: Bool {
        dirtyState.isContentDirty(currentContent: content)
    }

    var isDismissalBlocked: Bool {
        presentation.interactiveDismissDisabled(
            isContentDirty: isContentDirty,
            hasPhotos: !photoAttachments.isEmpty,
            isBusy: isBusy
        )
    }

    /// Writing means the author chose it; the composer's own guess never goes through here.
    var language: String {
        get { publishSettings.language }
        set { publishSettings.selectLanguage(newValue, isBusy: isBusy) }
    }

    var visibility: GraphQLEnum<HackersPub.PostVisibility> {
        get { publishSettings.visibility }
        set { publishSettings.selectVisibility(newValue, isBusy: isBusy) }
    }

    var isErrorPresented: Bool {
        get { presentation.isErrorPresented }
        set { presentation.setErrorPresented(newValue) }
    }

    private var photoAttachmentIDs: Set<PendingPhotoAttachment.ID> {
        Set(photoAttachments.map(\.id))
    }

    private var photoAttachmentsBinding: Binding<[PendingPhotoAttachment]> {
        Binding(
            get: { self.photoAttachments },
            set: { self.photoAttachments = $0 }
        )
    }
}

// MARK: - Editing

extension ComposeModel {
    func contentDidChange() {
        publishSettings.applyAutomaticLanguage(
            ComposeLanguageDetector.detect(in: content),
            isBusy: isBusy
        )
        updateMentionSearch()
    }

    func updateMentionSearch() {
        guard !isPreviewing, !isBusy else {
            mentionSearch.clear()
            return
        }
        mentionSearch.update(content: content, selectedRange: selectedTextRange)
    }

    func insertMention(_ actor: ComposeServices.MentionSuggestion) {
        guard let mention = mentionSearch.activeMention else { return }

        let handle = actor.handle.hasPrefix("@") ? String(actor.handle.dropFirst()) : actor.handle
        replaceText(
            in: ComposeMentionSupport.replacementRange(in: content, mention: mention),
            with: "@\(handle) "
        )
        mentionSearch.clear()
    }

    /// Returns whether the composer can close now. Otherwise the discard question is showing, or a
    /// request is running.
    func requestDismiss() -> Bool {
        presentation.requestDismiss(
            isContentDirty: isContentDirty,
            hasPhotos: !photoAttachments.isEmpty,
            isBusy: isBusy
        ) == .dismiss
    }

    private func replaceText(in range: NSRange, with replacement: String) {
        let length = content.utf16.count
        let location = max(0, min(range.location, length))
        let boundedRange = NSRange(
            location: location,
            length: max(0, min(range.length, length - location))
        )

        if let stringRange = Range(boundedRange, in: content) {
            content.replaceSubrange(stringRange, with: replacement)
        } else {
            content.append(replacement)
        }
        selectedTextRange = NSRange(location: location + replacement.utf16.count, length: 0)
    }
}

// MARK: - Reply and quote

extension ComposeModel {
    func reloadReplyContext(currentViewerHandle: String?) async {
        guard let replyToPostId else { return }

        let requestID = UUID()
        replyContextRequestID = requestID
        replyContext = nil
        replyContextErrorMessage = nil
        isLoadingReplyContext = true

        let outcome = await loadReplyContext(
            postID: replyToPostId,
            currentViewerHandle: currentViewerHandle,
            isCurrent: { replyContextRequestID == requestID },
            fetchPage: { cursor in
                try await services.fetchReplyContextPage(replyToPostId, cursor)
            }
        )

        guard replyContextRequestID == requestID else { return }
        isLoadingReplyContext = false

        switch outcome {
        case let .loaded(context):
            replyContext = context
            seedReplyMentions(context.mentionHandles)
        case let .failed(message):
            replyContextErrorMessage = message
        case .ignored:
            break
        }
    }

    func loadQuotedPost() async {
        guard let quotedPostId else { return }
        isLoadingQuotedPost = true
        didFailToLoadQuotedPost = false
        defer { isLoadingQuotedPost = false }

        do {
            quotedPost = try await services.fetchQuotedPost(quotedPostId)
        } catch {
            composeLogger.error("Unable to fetch quoted note preview")
            quotedPost = nil
        }
        didFailToLoadQuotedPost = quotedPost == nil
    }

    /// Puts the mentions in front of the text and moves the cursor along with it, so that an
    /// untouched cursor ends up right after the mentions.
    private func seedReplyMentions(_ handles: [String]) {
        let previousLength = content.utf16.count
        content = dirtyState.applyReplyMentionSeed(
            handles: handles,
            currentContent: content,
            isCurrent: !Task.isCancelled
        )
        selectedTextRange.location += content.utf16.count - previousLength
    }
}

// MARK: - Photos

extension ComposeModel {
    /// Starts loading and blocks publishing at once. Returns `nil` when nothing can be added.
    @discardableResult
    func addPhotos(_ loaders: [ComposePhotoLoader]) -> Task<Void, Never>? {
        guard let selection = submission.preparePhotoSelection(
            items: loaders,
            currentAttachmentIDs: photoAttachmentIDs,
            maximumAttachmentCount: Self.maximumPhotoAttachmentCount
        ) else {
            return nil
        }
        return Task {
            defer { submission.finishPhotoLoading(selection.token) }
            await loadPhotos(from: selection)
        }
    }

    func removePhoto(id: PendingPhotoAttachment.ID) {
        photoAttachments.removeAll { $0.id == id }
    }

    @discardableResult
    func generateAltText(for id: PendingPhotoAttachment.ID) async throws -> String {
        try await generateAltText(for: id, language: language, context: content)
    }

    private func loadPhotos(from selection: ComposePreparedPhotoSelection<ComposePhotoLoader>) async {
        var feedback = ComposePhotoLoadFeedback(omittedForLimitCount: selection.omittedForLimitCount)
        var loadedAttachments: [PendingPhotoAttachment] = []

        for load in selection.items {
            do {
                guard let data = try await load(),
                      let image = ImagePayloadPolicy.decodedThumbnail(from: data)
                else {
                    feedback.recordFailure()
                    continue
                }
                loadedAttachments.append(PendingPhotoAttachment(data: data, image: image))
            } catch is CancellationError {
                return
            } catch {
                feedback.recordFailure()
                composeLogger.error("Unable to load photo attachment")
            }
        }

        guard let attachmentsToAppend = submission.loadedPhotosToAppend(
            loadedAttachments,
            for: selection.token,
            currentAttachmentIDs: photoAttachmentIDs
        ) else {
            return
        }

        photoAttachments.append(contentsOf: attachmentsToAppend)
        if let message = feedback.localizedMessage() {
            presentation.showError(message)
        }
    }

    private func uploadPhotos(for note: PreparedNote) async throws -> [HackersPub.CreateNoteMediumInput] {
        var snapshot = note.attachments
        for index in snapshot.indices
            where snapshot[index].alt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            snapshot[index].alt = try await generateAltText(
                for: snapshot[index].id,
                language: note.settings.language,
                context: note.settings.content
            )
        }

        let adapter = ComposePhotoAttachmentUploadAdapter(attachments: photoAttachmentsBinding)
        return try await adapter.upload(snapshot: snapshot) { attachment in
            try await services.uploadImage(attachment.data).id
        }
    }

    private func generateAltText(
        for id: PendingPhotoAttachment.ID,
        language: String,
        context: String
    ) async throws -> String {
        let generator = ComposePhotoAltTextGenerator(attachments: photoAttachmentsBinding)
        return try await generator.generate(
            for: id,
            upload: { data in
                let uploaded = try await services.uploadImage(data)
                guard let nodeID = uploaded.nodeID else {
                    throw MediumUploadError.missingPayload("medium.id")
                }
                return ComposePhotoAltTextGenerator.UploadedMedium(id: uploaded.id, nodeID: nodeID)
            },
            generateAltText: { mediumNodeID in
                try await services.generateAltText(mediumNodeID, language, context)
            }
        )
    }
}

// MARK: - Publishing

extension ComposeModel {
    /// What the author saw when they tapped Post. Later edits do not reach the server.
    private struct PreparedNote {
        let settings: ComposePreparedPublishSettings
        let attachments: [PendingPhotoAttachment]
        let replyTargetID: String?
        let quotedPostID: String?

        func request(media: [HackersPub.CreateNoteMediumInput]) -> CreateNoteDispatchRequest {
            CreateNoteDispatchRequest(
                content: settings.content,
                language: settings.language,
                visibility: settings.visibility,
                media: media,
                replyTargetID: replyTargetID,
                quotedPostID: quotedPostID
            )
        }
    }

    /// Takes a snapshot of the note and starts sending it. The task's value says whether the note
    /// was published and the composer can close. Returns `nil` when nothing was started.
    func publish() -> Task<Bool, Never>? {
        guard canPost else { return nil }

        do {
            // The coordinator is busy before the snapshot exists, so a second tap cannot get in.
            let prepared = try submission.prepareSubmission { (revision: ComposeSubmissionRevision) in
                try prepareNote(revision: revision)
            }
            guard let prepared else { return nil }
            return Task { await send(prepared) }
        } catch {
            showPublishError(error)
            return nil
        }
    }

    private func prepareNote(revision: ComposeSubmissionRevision) throws -> PreparedNote {
        let settings = publishSettings.prepared(
            content: content,
            effectiveVisibility: resolvedReplyContext?.visibility,
            revision: revision
        )
        guard isSupportedCreateNoteVisibility(settings.visibility) else {
            throw ComposeNoteDispatchError.unsupportedVisibility
        }
        return PreparedNote(
            settings: settings,
            attachments: photoAttachments,
            replyTargetID: resolvedReplyContext?.postID,
            quotedPostID: quotedPostId
        )
    }

    private func send(_ prepared: ComposePreparedSubmission<PreparedNote>) async -> Bool {
        do {
            let attempt = try await submission.perform(
                prepared,
                upload: { note in
                    try await self.uploadPhotos(for: note)
                },
                submit: { note, media in
                    try await self.services.noteDispatcher.submit(note.request(media: media))
                }
            )
            guard case let .completed(outcome) = attempt else { return false }

            let result = outcome.presentationResult
            guard presentation.handleSubmissionResult(result) == .dismiss,
                  case let .created(noteID) = outcome
            else {
                return false
            }

            composeLogger.info("Published note")
            rememberLanguage(of: prepared, after: result)
            announce(noteID: noteID, replyTargetID: prepared.value.replyTargetID)
            return true
        } catch is CancellationError {
            composeLogger.info("Cancelled note submission")
            return false
        } catch {
            showPublishError(error)
            return false
        }
    }

    private func rememberLanguage(
        of prepared: ComposePreparedSubmission<PreparedNote>,
        after result: ComposeNoteSubmissionResult
    ) {
        if let language = prepared.value.settings.localeToPersist(
            after: result,
            successfulRevision: prepared.revision,
            comparedTo: services.rememberedLanguage()
        ) {
            services.rememberLanguage(language)
        }
    }

    private func announce(noteID: String, replyTargetID: String?) {
        if let event = PostContentEvent.replyCreated(createdPostID: noteID, replyTargetID: replyTargetID) {
            services.publishEvent(event)
        } else {
            services.refreshTimelines()
        }
    }

    private func showPublishError(_ error: any Error) {
        if case ComposeNoteDispatchError.unsupportedVisibility = error {
            presentation.showError(error.localizedDescription)
            return
        }
        composeLogger.error("Unable to create note")
        presentation.showError(
            NSLocalizedString("compose.error.failed", comment: "Failed to create note")
        )
    }
}

private extension CreateNoteDispatchOutcome {
    var presentationResult: ComposeNoteSubmissionResult {
        switch self {
        case .created:
            .success
        case let .invalidInput(path):
            .invalidInput(inputPath: path)
        case .notAuthenticated:
            .notAuthenticated
        case .failed:
            .failed
        }
    }
}
