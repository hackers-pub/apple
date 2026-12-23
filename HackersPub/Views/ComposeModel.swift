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
    /// An earlier composer in the same place ended without publishing or discarding this.
    private(set) var recoverableDraft: RecoveryDraft<ComposeRecoveryContent>?
    /// The last attempt got no answer, so the note may already be public.
    private(set) var isDeliveryUnconfirmed = false
    private(set) var submissionProgress: ComposeSubmissionProgress?
    private(set) var isCancellingUpload = false

    private var account: ComposeAccount?
    @ObservationIgnored private var openedAccountID: String?
    /// Typing waits for the recovery file, which takes milliseconds, but never for the network.
    private var isPreparingRecovery: Bool
    private var replyContext: ReplyContext?
    private var publishSettings: ComposePublishSettings
    private var dirtyState: ComposeDirtyState
    @ObservationIgnored private var replyContextRequestID = UUID()
    @ObservationIgnored private let submission = ComposeSubmissionCoordinator()
    @ObservationIgnored private let services: ComposeServices
    @ObservationIgnored private let autosaver: RecoveryDraftAutosaver<ComposeRecoveryContent>
    @ObservationIgnored private let recoveryContext: RecoveryDraftKey.Context
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var publication: Task<Bool, Never>?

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
                ?? "en"
        )
        // Text the composer was opened with, such as a shared link, gets its own place. Restoring
        // an ordinary unsent note over it would mix up two notes.
        recoveryContext = .note(replyTo: replyToPostId, quoting: quotedPostId, seed: seededContent)
        autosaver = RecoveryDraftAutosaver(
            store: services.recoveryDrafts,
            isAccountCurrent: { services.recoveryAccountID() == $0 }
        )
        let account = services.currentAccount()
        self.account = account
        isPreparingRecovery = services.recoveryAccountID() != nil
        if let account {
            publishSettings.applyDefaults(
                visibility: account.defaultVisibility,
                quotePolicy: account.defaultQuotePolicy
            )
        }
    }

    /// Fills in what the composer needs from the account, then loads the reply it answers.
    func start() async {
        guard !hasStarted else { return }
        hasStarted = true

        await openRecovery()
        isPreparingRecovery = false
        if account == nil, let account = await services.loadAccount() {
            adopt(account)
        }
        await openRecovery()
        await reloadReplyContext()
    }

    /// Whose text this is. The view watches it, because it can become known while someone writes.
    var recoveryAccountID: String? {
        services.recoveryAccountID()
    }

    func recoveryAccountDidChange() async {
        guard hasStarted else { return }
        if account == nil, let account = services.currentAccount() {
            adopt(account)
        }
        await openRecovery()
    }

    private func adopt(_ account: ComposeAccount) {
        self.account = account
        publishSettings.applyDefaults(
            visibility: account.defaultVisibility,
            quotePolicy: account.defaultQuotePolicy
        )
    }

    /// Only the first account counts: the text belongs to whoever began it.
    private func openRecovery() async {
        guard openedAccountID == nil, let accountID = services.recoveryAccountID() else { return }
        openedAccountID = accountID
        recoverableDraft = await autosaver.open(RecoveryDraftKey(accountID: accountID, context: recoveryContext))
        // Text typed before this has not been saved yet.
        saveRecoveryDraft()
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
        !isBusy && !isPreparingRecovery && isReplyContextResolved
    }

    var canPost: Bool {
        // Until a restored note is complete, the composer still shows what it was opened with.
        publishBlocker == nil && !isPreparingRecovery
    }

    var publishBlocker: ComposePublishBlocker? {
        if !isReplyContextResolved { return .replyContext }
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, photoAttachments.isEmpty {
            return .empty
        }
        // The server refuses blank alt text, and nobody should publish a description unseen.
        if photoAttachments.contains(where: { !$0.hasAltText }) { return .missingAltText }
        if photoAttachments.contains(where: \.needsAltReview) { return .unreviewedAltText }
        guard let effectiveVisibility else { return .visibility }
        return publishSettings.effectiveQuotePolicy(for: effectiveVisibility) == nil ? .quotePolicy : nil
    }

    /// Who will see the note: a reply always follows the post it answers.
    var effectiveVisibility: GraphQLEnum<HackersPub.PostVisibility>? {
        resolvedReplyContext?.visibility ?? publishSettings.visibility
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

    /// `nil` while the account's default is unknown and the author has not picked anything.
    var visibility: GraphQLEnum<HackersPub.PostVisibility>? {
        get { publishSettings.visibility }
        set {
            guard let newValue else { return }
            publishSettings.selectVisibility(newValue, isBusy: isBusy)
        }
    }

    var quotePolicy: GraphQLEnum<HackersPub.QuotePolicy>? {
        get { publishSettings.quotePolicy }
        set {
            guard let newValue else { return }
            publishSettings.selectQuotePolicy(newValue, isBusy: isBusy)
        }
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

    /// Call when the author chose to throw the note away.
    func discard() {
        autosaver.finish()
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

// MARK: - Recovery

extension ComposeModel {
    var isRecoveryOffered: Bool {
        recoverableDraft != nil
    }

    /// Everything the recovery file holds besides the image bytes.
    var recoveryContent: ComposeRecoveryContent {
        ComposeRecoveryContent(
            content: content,
            language: publishSettings.isLanguageManuallySelected ? publishSettings.language : nil,
            visibility: publishSettings.isVisibilityManuallySelected ? publishSettings.visibility?.rawValue : nil,
            quotePolicy: publishSettings.isQuotePolicyManuallySelected ? publishSettings.quotePolicy?.rawValue : nil,
            isDeliveryUnconfirmed: isDeliveryUnconfirmed,
            photos: photoAttachments.map {
                ComposeRecoveryContent.Photo(
                    id: $0.id,
                    alt: $0.alt,
                    needsAltReview: $0.needsAltReview,
                    mediumID: $0.uploadedMediumID,
                    mediumNodeID: $0.uploadedMediumNodeID
                )
            }
        )
    }

    func recoveryContentDidChange() {
        guard canSaveRecovery else { return }
        autosaver.schedule { self.recoveryDraft }
    }

    /// Saves without waiting, for when the app may be about to end.
    func saveRecoveryDraft() {
        guard canSaveRecovery else { return }
        autosaver.save(recoveryDraft)
    }

    @discardableResult
    func restoreRecoveredDraft() -> Task<Void, Never>? {
        guard let draft = recoverableDraft else { return nil }
        recoverableDraft = nil
        isPreparingRecovery = true
        return Task {
            await restore(draft)
            isPreparingRecovery = false
        }
    }

    private func restore(_ draft: RecoveryDraft<ComposeRecoveryContent>) async {
        var photos: [PendingPhotoAttachment] = []
        for photo in draft.content.photos {
            guard let data = draft.images[photo.id],
                  let image = await ImagePayloadPolicy.loadThumbnail(from: data)
            else {
                continue
            }
            var attachment = PendingPhotoAttachment(id: photo.id, data: data, image: image)
            if photo.needsAltReview {
                attachment.applyGeneratedAlt(photo.alt)
            } else {
                attachment.alt = photo.alt
            }
            if let mediumID = photo.mediumID {
                attachment.recordUploadedMedium(id: mediumID, nodeID: photo.mediumNodeID)
            }
            photos.append(attachment)
        }

        // Text typed while the account was still loading stays, after the restored text.
        content = isContentDirty ? draft.content.content + "\n\n" + content : draft.content.content
        selectedTextRange = NSRange(location: content.utf16.count, length: 0)
        dirtyState.skipReplyMentionSeed()
        photoAttachments = photos + photoAttachments
        isDeliveryUnconfirmed = draft.content.isDeliveryUnconfirmed
        if let language = draft.content.language {
            publishSettings.selectLanguage(language, isBusy: false)
        }
        if let visibility = draft.content.visibility {
            publishSettings.selectVisibility(GraphQLEnum(rawValue: visibility), isBusy: false)
        }
        if let quotePolicy = draft.content.quotePolicy {
            publishSettings.selectQuotePolicy(GraphQLEnum(rawValue: quotePolicy), isBusy: false)
        }
    }

    func discardRecoveredDraft() {
        recoverableDraft = nil
        autosaver.save(recoveryDraft)
    }

    func waitForRecoverySaves() async {
        await autosaver.waitUntilIdle()
    }

    /// The older text must not be overwritten before the author has decided about it.
    private var canSaveRecovery: Bool {
        !isPreparingRecovery && recoverableDraft == nil
    }

    private var recoveryDraft: RecoveryDraft<ComposeRecoveryContent>? {
        // A note about a news story can be posted as it was prepared, without a change.
        guard isContentDirty || !photoAttachments.isEmpty || isDeliveryUnconfirmed else { return nil }
        return RecoveryDraft(
            content: recoveryContent,
            images: Dictionary(uniqueKeysWithValues: photoAttachments.map { ($0.id, $0.data) })
        )
    }
}

// MARK: - Reply and quote

extension ComposeModel {
    func reloadReplyContext() async {
        guard let replyToPostId else { return }

        let requestID = UUID()
        replyContextRequestID = requestID
        replyContext = nil
        replyContextErrorMessage = nil
        isLoadingReplyContext = true

        let outcome = await loadReplyContext(
            postID: replyToPostId,
            currentViewerHandle: account?.handle,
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
        let (language, context) = (language, content)
        return try await boundToSession {
            try await generateAltText(for: id, language: language, context: context)
        }
    }

    private func loadPhotos(from selection: ComposePreparedPhotoSelection<ComposePhotoLoader>) async {
        var feedback = ComposePhotoLoadFeedback(omittedForLimitCount: selection.omittedForLimitCount)
        var loadedAttachments: [PendingPhotoAttachment] = []

        for load in selection.items {
            do {
                guard let data = try await load() else {
                    feedback.recordFailure()
                    continue
                }
                let photo = try await PreparedPhoto.prepare(data)
                loadedAttachments.append(PendingPhotoAttachment(data: photo.data, image: photo.thumbnail))
            } catch is CancellationError {
                return
            } catch {
                feedback.recordFailure(error)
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
        let adapter = ComposePhotoAttachmentUploadAdapter(attachments: photoAttachmentsBinding)
        return try await adapter.upload(snapshot: note.attachments) { attachment in
            let number = (note.attachments.firstIndex { $0.id == attachment.id } ?? 0) + 1
            submissionProgress = .uploading(photo: number, count: note.attachments.count)
            do {
                return try await services.uploadImage(attachment.data).id
            } catch {
                throw ComposePhotoUploadFailure(photoNumber: number, cause: error)
            }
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
                    throw MediumUploadError.missingPayload(.mediumID)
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
                quotePolicy: settings.quotePolicy,
                media: media,
                replyTargetID: replyTargetID,
                quotedPostID: quotedPostID
            )
        }
    }

    /// Takes a snapshot of the note and starts sending it. The task's value says whether the note
    /// was published and the composer can close. Returns `nil` when nothing was started.
    ///
    /// After an attempt that got no answer, the author has to confirm a repeat.
    func publish(confirmingRepeat: Bool = false) -> Task<Bool, Never>? {
        // Until the author has decided about an older note, nobody knows whether this one repeats it.
        guard canPost, recoverableDraft == nil else { return nil }
        guard !isDeliveryUnconfirmed || confirmingRepeat else {
            presentation.showsUnconfirmedDelivery = true
            return nil
        }

        do {
            let binding = try sessionBinding()
            // The coordinator is busy before the snapshot exists, so a second tap cannot get in.
            let prepared = try submission.prepareSubmission { (revision: ComposeSubmissionRevision) in
                try prepareNote(revision: revision)
            }
            guard let prepared else { return nil }
            // The uploads can find out that the session is over, which closes the composer.
            saveRecoveryDraft()
            let publication = Task {
                defer { finishPublication() }
                return await AuthRequestCredentialBinding.$current.withValue(binding) {
                    await send(prepared)
                }
            }
            self.publication = publication
            return publication
        } catch {
            showPublishError(error)
            return nil
        }
    }

    /// Stops the photo uploads and leaves the composer as it is. Does nothing once the note itself is
    /// being sent, because then nobody could tell whether it was posted.
    func cancelUpload() {
        guard isSubmitting, submissionProgress != .sending, let publication else { return }
        isCancellingUpload = true
        publication.cancel()
    }

    private func finishPublication() {
        publication = nil
        submissionProgress = nil
        isCancellingUpload = false
    }

    private func prepareNote(revision: ComposeSubmissionRevision) throws -> PreparedNote {
        let settings = try publishSettings.prepared(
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
                    // Nothing suspends between the last check for cancellation and this line.
                    self.submissionProgress = .sending
                    return try await self.submitMarked(note.request(media: media))
                }
            )
            guard case let .completed(outcome) = attempt else { return false }

            let result = outcome.presentationResult
            guard presentation.handleSubmissionResult(result) == .dismiss,
                  case let .created(noteID) = outcome
            else {
                forgetUploads(refusedBy: outcome)
                return false
            }

            composeLogger.info("Published note")
            autosaver.finish()
            rememberLanguage(of: prepared, after: result)
            announce(noteID: noteID, replyTargetID: prepared.value.replyTargetID)
            return true
        } catch ComposeNoteDispatchError.unconfirmed {
            presentation.showsUnconfirmedDelivery = true
            return false
        } catch where Task.isCancelled {
            composeLogger.info("Cancelled note submission")
            return false
        } catch {
            showPublishError(error)
            return false
        }
    }

    /// The app can end before the answer arrives. So the device remembers that the note may be posted
    /// before the request leaves, and forgets it again when the server certainly did not post it.
    private func submitMarked(_ request: CreateNoteDispatchRequest) async throws -> CreateNoteDispatchOutcome {
        // An earlier attempt without an answer stays open whatever happens to this one.
        let wasUnconfirmed = isDeliveryUnconfirmed
        isDeliveryUnconfirmed = true
        saveRecoveryDraft()
        await autosaver.waitUntilIdle()

        do {
            let outcome = try await services.noteDispatcher.submit(request)
            if case .created = outcome { return outcome }
            isDeliveryUnconfirmed = wasUnconfirmed
            saveRecoveryDraft()
            return outcome
        } catch ComposeNoteDispatchError.unconfirmed {
            throw ComposeNoteDispatchError.unconfirmed
        } catch {
            isDeliveryUnconfirmed = wasUnconfirmed
            saveRecoveryDraft()
            throw error
        }
    }

    /// A refused medium may be gone from the server. The next attempt uploads the photos again.
    private func forgetUploads(refusedBy outcome: CreateNoteDispatchOutcome) {
        guard case let .invalidInput(path) = outcome, path.lowercased().contains("medi") else { return }
        for index in photoAttachments.indices {
            photoAttachments[index].forgetUploadedMedium()
        }
    }

    /// The live session, as long as it still belongs to the account this composer was opened with.
    private func sessionBinding() throws -> AuthRequestCredentialBinding {
        if let account, services.currentAccount()?.id != account.id {
            throw ServiceResponseError.notAuthenticated
        }
        if let openedAccountID, services.recoveryAccountID() != openedAccountID {
            throw ServiceResponseError.notAuthenticated
        }
        return services.sessionBinding()
    }

    private func boundToSession<Value: Sendable>(
        _ operation: () async throws -> Value
    ) async throws -> Value {
        try await AuthRequestCredentialBinding.$current.withValue(sessionBinding(), operation: operation)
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
        if let failure = error as? ComposePhotoUploadFailure {
            presentation.showError(failure.message)
            return
        }
        presentation.showError(UserFacingErrorMapper.map(error, context: .compose).localizedDescription)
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
