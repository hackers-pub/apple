@preconcurrency import Apollo
import PhotosUI
import SwiftUI

struct ArticleEditorView: View {
    static let maximumPhotoAttachmentCount = ArticlePhotoCapacityPolicy.maximumAttachmentCount

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let draftId: String?
    let seed: ArticleEditSeed?
    let onComplete: () -> Void
    private let articleSourceMediumDispatcher: ArticleSourceMediumDispatcher

    @State private var title = ""
    @State private var content = ""
    @State private var tags: [String] = []
    @State private var tagInput = ""
    @State private var workflow: ArticleDraftWorkflow
    @State private var recovery: ArticleRecovery
    @State private var didCallComplete = false
    @State private var slug = ArticleSlug()
    @State private var language = Locale.current.language.languageCode?.identifier ?? "en"
    @State private var didSelectLanguageManually = false
    @State private var allowLlmTranslation = true
    @State private var showPublishOptions = false
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var isPublishing = false
    @State private var isLoadingPhotoAttachments = false
    @State private var isUploadingPhotoAttachments = false
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var photoAttachments: [ArticlePhotoAttachment] = []
    @State private var editingPhotoAttachment: ArticlePhotoAttachmentEditorTarget?
    @State private var showPreview = false
    @State private var errorMessage: String?
    @State private var changeTracker = ArticleEditorChangeTracker()
    @State private var mutationCoordinator = ArticleEditorMutationCoordinator()
    @State private var photoUploadCoordinator = ArticlePhotoUploadCoordinator()
    @State private var showDiscardConfirmation = false
    @State private var draftLoadFailure: ArticleDraftLoadFailure?

    init(
        draftId: String? = nil,
        seed: ArticleEditSeed? = nil,
        articleSourceMediumDispatcher: ArticleSourceMediumDispatcher = .live,
        draftServices: ArticleDraftServices = .live,
        recoveryDrafts: RecoveryDraftStore = .shared,
        onComplete: @escaping () -> Void = {}
    ) {
        self.draftId = draftId
        self.seed = seed
        self.articleSourceMediumDispatcher = articleSourceMediumDispatcher
        self.onComplete = onComplete
        _workflow = State(initialValue: ArticleDraftWorkflow(services: draftServices))
        _recovery = State(initialValue: ArticleRecovery(store: recoveryDrafts))
    }

    private var htmlContent: String {
        HTMLStyles.wrapHTML(
            workflow.mediumURLs.html(fromMarkdown: content),
            css: HTMLStyles.composePreviewCSS
        )
    }

    private var isBusy: Bool {
        isLoading || isSaving || isPublishing || isLoadingPhotoAttachments || isUploadingPhotoAttachments
    }

    private var hasValidTitle: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var hasContent: Bool {
        hasValidTitle
            || !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !currentSnapshot.tags.isEmpty
    }

    private var operationGate: ArticleEditorOperationGate {
        ArticleEditorOperationGate(
            hasValidTitle: hasValidTitle,
            hasContent: hasContent,
            isLoading: isLoading,
            isSaving: isSaving,
            isPublishing: isPublishing,
            isLoadingPhotoAttachments: isLoadingPhotoAttachments,
            isUploadingPhotoAttachments: isUploadingPhotoAttachments
        )
    }

    private var remainingPhotoCapacity: Int {
        ArticlePhotoCapacityPolicy.remainingCapacity(
            currentCount: photoAttachments.count,
            maximumCount: Self.maximumPhotoAttachmentCount
        )
    }

    private var currentSnapshot: ArticleEditorSnapshot {
        ArticleEditorSnapshot(
            title: title,
            content: content,
            tags: ArticleTagNormalizer.merged(existing: tags, input: tagInput),
            slug: slug.value,
            language: language,
            allowLlmTranslation: allowLlmTranslation,
            pendingPhotos: photoAttachments.map {
                ArticlePendingPhotoSnapshot(id: $0.id, alt: $0.alt)
            },
            publishedMediumIDs: []
        )
    }

    private var hasChanges: Bool {
        changeTracker.hasChanges(comparedTo: currentSnapshot)
    }

    private var canSaveDraft: Bool {
        operationGate.canStartSaveDraft
    }

    private var canOpenPublishOptions: Bool {
        operationGate.canStartPublish
    }

    private var pageAnimation: Animation? {
        reduceMotion ? nil : .snappy(duration: 0.28)
    }

    private func pageTransition(from edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity)
    }

    private var isEditingPublishedArticle: Bool {
        seed != nil
    }

    private var editedSlug: Binding<String> {
        Binding(
            get: { slug.value },
            set: { slug.edit($0) }
        )
    }

    private var showsConflict: Binding<Bool> {
        Binding(
            get: { workflow.conflictingRevision != nil },
            set: { if !$0 { workflow.dismissConflict() } }
        )
    }

    /// Unsaved edits without the image bytes. Changes to it start the recovery timer.
    private var recoveryContent: ArticleRecoveryContent {
        ArticleRecoveryContent(
            text: currentSnapshot.draftText,
            customSlug: slug.isCustom ? slug.value : nil,
            selectedLanguage: didSelectLanguageManually ? language : nil,
            allowLlmTranslation: allowLlmTranslation,
            identity: workflow.identity,
            photos: photoAttachments.map {
                ArticleRecoveryContent.Photo(id: $0.id, alt: $0.alt, mediumID: $0.uploadedMediumID)
            },
            mediumURLs: workflow.mediumURLs
        )
    }

    private var selectedLanguage: Binding<String> {
        Binding(
            get: { language },
            set: { newValue in
                language = newValue
                didSelectLanguageManually = true
            }
        )
    }

    private var navigationTitle: String {
        if seed != nil {
            return NSLocalizedString("article.edit", comment: "Edit article")
        }
        if draftId != nil {
            return NSLocalizedString("article.editDraft", comment: "Edit draft")
        }
        return NSLocalizedString("article.new", comment: "New article")
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView()
                } else if let draftLoadFailure {
                    draftLoadFailureView(for: draftLoadFailure)
                } else if showPublishOptions {
                    PublishArticleOptionsView(
                        slug: editedSlug,
                        language: selectedLanguage,
                        allowLlmTranslation: $allowLlmTranslation,
                        showsSlug: !isEditingPublishedArticle,
                        actionTitle: isEditingPublishedArticle
                            ? NSLocalizedString("article.update", comment: "Update article")
                            : NSLocalizedString("article.publish", comment: "Publish"),
                        isPublishing: isPublishing,
                        isDisabled: isBusy,
                        onCancel: { setPublishOptions(visible: false) },
                        onPublish: {
                            perform { await publish() }
                        }
                    )
                    .transition(pageTransition(from: .trailing))
                } else {
                    VStack(spacing: 0) {
                        ComposeModePicker(isPreviewing: $showPreview)
                            .padding()

                        if showPreview {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 16) {
                                    if !title.isEmpty {
                                        Text(title)
                                            .font(.largeTitle.bold())
                                    }
                                    PostContentDetailView(html: htmlContent, media: [])
                                }
                                .padding()
                            }
                            .scrollDismissesKeyboard(.interactively)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 24) {
                                    ArticleMetadataEditor(
                                        title: $title,
                                        tags: $tags,
                                        tagInput: $tagInput,
                                        showsTitleHint: !hasValidTitle && hasContent,
                                        onTitleChange: handleTitleChange
                                    )

                                    ArticlePhotoAttachmentEditor(
                                        attachments: photoAttachments,
                                        isLoading: isLoadingPhotoAttachments,
                                        isUploading: isUploadingPhotoAttachments,
                                        canAttachMedia: !isBusy,
                                        remainingPhotoCapacity: remainingPhotoCapacity,
                                        selectedItems: $selectedPhotoItems,
                                        onRemove: { id in
                                            guard photoUploadCoordinator.requestAttachmentMutation() else { return }
                                            photoAttachments.removeAll { $0.id == id }
                                        },
                                        onEdit: { id in
                                            guard photoUploadCoordinator.requestAttachmentMutation() else { return }
                                            editingPhotoAttachment = ArticlePhotoAttachmentEditorTarget(id: id)
                                        },
                                        onUpload: {
                                            perform { await uploadPhotoAttachments() }
                                        }
                                    )

                                    VStack(alignment: .leading, spacing: 10) {
                                        Text(NSLocalizedString("article.content", comment: "Article content"))
                                            .font(.headline)
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 30)

                                        ArticleMarkdownTextEditor(
                                            text: $content,
                                            placeholder: NSLocalizedString("article.content.placeholder", comment: "Article content placeholder")
                                        )
                                        .onChange(of: content) { _, _ in
                                            detectLanguageFromCurrentDraft()
                                        }
                                    }
                                }
                                .padding(.horizontal)
                                .padding(.bottom, 32)
                            }
                            .scrollDismissesKeyboard(.interactively)
                        }
                    }
                    .transition(pageTransition(from: .leading))
                    .disabled(isBusy)
                }
            }
            .background(Color(.systemGroupedBackground))
            .animation(pageAnimation, value: showPublishOptions)
            .navigationTitle(showPublishOptions ? publishOptionsTitle : navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(
                        NSLocalizedString("common.cancel", comment: "Cancel"),
                        systemImage: showPublishOptions ? "chevron.backward" : "xmark"
                    ) {
                        if showPublishOptions {
                            setPublishOptions(visible: false)
                        } else {
                            requestClose()
                        }
                    }
                    .disabled(isBusy)
                }
                if !showPublishOptions {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if !isEditingPublishedArticle {
                            Button {
                                perform { await saveDraft() }
                            } label: {
                                if isSaving {
                                    ProgressView()
                                } else {
                                    Label(
                                        NSLocalizedString("article.saveDraft", comment: "Save draft"),
                                        systemImage: "tray.and.arrow.down"
                                    )
                                }
                            }
                            .disabled(!canSaveDraft)
                        }

                        Button(
                            isEditingPublishedArticle
                                ? NSLocalizedString("article.update", comment: "Update article")
                                : NSLocalizedString("article.publish", comment: "Publish"),
                            systemImage: "paperplane",
                            action: openPublishOptions
                        )
                        .disabled(!canOpenPublishOptions)
                    }
                }
            }
            .task {
                await initialize()
            }
            .onChange(of: recoveryContent) {
                recovery.schedule { recoveryDraft }
            }
            .onChange(of: RecoveryAccount.currentID) {
                // The app can start offline and learn later whose text this is.
                guard recovery.isReady, recovery.accountID == nil else { return }
                Task {
                    await openRecovery()
                    recovery.save(recoveryDraft)
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    recovery.save(recoveryDraft)
                }
            }
            .onDisappear {
                // Closing with the X button or a swipe also has to bring a saved draft into the list.
                if workflow.hasSaved, !didCallComplete {
                    didCallComplete = true
                    onComplete()
                }
            }
            .modifier(
                ComposeRecoveryOfferAlert(
                    isOffered: recovery.offer != nil,
                    restore: restoreRecoveredDraft,
                    discard: { recovery.discardOffer(replacingWith: recoveryDraft) }
                )
            )
            .confirmationDialog(
                NSLocalizedString("article.conflict.title", comment: "The draft changed elsewhere"),
                isPresented: showsConflict,
                titleVisibility: .visible,
                presenting: workflow.conflictingRevision
            ) { revision in
                Button(NSLocalizedString("article.conflict.copy", comment: "Save the local text as a new draft")) {
                    perform { await saveConflictCopy() }
                }
                Button(
                    NSLocalizedString("article.conflict.overwrite", comment: "Replace the newer version"),
                    role: .destructive
                ) {
                    workflow.overwriteOnNextSave(revision: revision)
                    perform { await saveDraft() }
                }
                Button(
                    NSLocalizedString("article.conflict.reload", comment: "Drop the local text for the newer version"),
                    role: .destructive
                ) {
                    perform { await reloadConflictingDraft() }
                }
                Button(NSLocalizedString("common.cancel", comment: "Cancel"), role: .cancel) {}
            } message: { _ in
                Text(NSLocalizedString("article.conflict.message", comment: "Explains the draft conflict choices"))
            }
            .onChange(of: selectedPhotoItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                selectedPhotoItems = []
                Task {
                    await loadPhotoAttachments(from: newItems)
                }
            }
            .sheet(item: $editingPhotoAttachment) { target in
                if let index = photoAttachments.firstIndex(where: { $0.id == target.id }) {
                    ArticlePhotoDetailsSheet(attachment: $photoAttachments[index])
                }
            }
            .alert(
                NSLocalizedString("compose.error.title", comment: "Error"),
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: {
                        if !$0 {
                            errorMessage = nil
                        }
                    }
                )
            ) {
                Button(NSLocalizedString("compose.error.ok", comment: "OK"), role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .confirmationDialog(
                NSLocalizedString("article.discard.title", comment: "Discard article changes title"),
                isPresented: $showDiscardConfirmation,
                titleVisibility: .visible
            ) {
                if !isEditingPublishedArticle && canSaveDraft && photoAttachments.isEmpty {
                    Button(NSLocalizedString("article.discard.saveAndClose", comment: "Save draft and close")) {
                        perform {
                            if case .saved = await saveDraft() {
                                complete()
                            }
                        }
                    }
                }
                if !isEditingPublishedArticle && !photoAttachments.isEmpty {
                    Button(NSLocalizedString(
                        "article.discard.pendingPhotosAction",
                        comment: "Keep editing to upload pending photos"
                    )) {}
                }
                Button(
                    NSLocalizedString("article.discard.action", comment: "Discard article changes"),
                    role: .destructive
                ) {
                    recovery.finish()
                    dismiss()
                }
                Button(NSLocalizedString("common.cancel", comment: "Cancel"), role: .cancel) {}
            } message: {
                Text(NSLocalizedString(
                    photoAttachments.isEmpty
                        ? "article.discard.message"
                        : "article.discard.pendingPhotosMessage",
                    comment: "Unsaved article changes message"
                ))
            }
            .interactiveDismissDisabled(hasChanges || isBusy)
        }
        .overlay {
            if let progress = photoUploadCoordinator.progress {
                ComposeSubmissionProgressView(
                    progress: progress,
                    isCancelling: photoUploadCoordinator.isCancelling,
                    onCancel: photoUploadCoordinator.cancel
                )
            }
        }
        .animation(.default, value: photoUploadCoordinator.progress == nil)
    }

    private var publishOptionsTitle: String {
        isEditingPublishedArticle
            ? NSLocalizedString("article.updateOptions", comment: "Update article options")
            : NSLocalizedString("article.publishOptions", comment: "Publish article options")
    }

    private func setPublishOptions(visible: Bool) {
        withAnimation(pageAnimation) {
            showPublishOptions = visible
        }
    }

    private func openPublishOptions() {
        detectLanguageFromCurrentDraft()
        guard !isEditingPublishedArticle, !workflow.hasStoredDraft else {
            setPublishOptions(visible: true)
            return
        }
        perform {
            if case .saved = await saveDraft() {
                setPublishOptions(visible: true)
            }
        }
    }

    private func draftLoadFailureView(for failure: ArticleDraftLoadFailure) -> some View {
        VStack(spacing: 16) {
            ContentUnavailableView(
                draftLoadFailureMessage(for: failure),
                systemImage: "exclamationmark.triangle"
            )

            HStack(spacing: 12) {
                Button(NSLocalizedString("common.retry", comment: "Retry")) {
                    Task {
                        await initialize()
                    }
                }
                .buttonStyle(.borderedProminent)

                Button(NSLocalizedString("common.close", comment: "Close")) {
                    dismiss()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding()
    }

    private func draftLoadFailureMessage(for failure: ArticleDraftLoadFailure) -> String {
        switch failure {
        case .notFound:
            NSLocalizedString("article.draft.notFound", comment: "Article draft not found")
        case .failed:
            NSLocalizedString("article.draft.loadFailed", comment: "Article draft load failed")
        }
    }

    private func initialize() async {
        guard !recovery.isReady else { return }
        draftLoadFailure = nil
        if let seed {
            initialize(with: seed)
        } else if let draftId {
            isLoading = true
            defer { isLoading = false }
            do {
                guard let text = try await workflow.load(id: draftId) else {
                    draftLoadFailure = .notFound
                    return
                }
                show(text)
            } catch {
                draftLoadFailure = .failed
                return
            }
        }
        recordCurrentBaseline()
        await openRecovery()
        if let seed {
            await workflow.loadPublishedMedia(articleID: seed.articleId, content: seed.content)
        }
    }

    private func show(_ text: ArticleDraftText) {
        title = text.title
        content = text.content
        tags = text.tags
        tagInput = ""
        slug.titleDidChange(text.title)
        detectLanguageFromCurrentDraft()
    }

    private var recoveryContext: RecoveryDraftKey.Context {
        if let seed {
            return .publishedArticle(id: seed.articleId)
        }
        return draftId.map { .articleDraft(id: $0) } ?? .newArticle
    }

    private func openRecovery() async {
        await recovery.open(accountID: RecoveryAccount.currentID, context: recoveryContext)
    }

    private var recoveryDraft: RecoveryDraft<ArticleRecoveryContent>? {
        guard hasChanges else { return nil }
        return RecoveryDraft(
            content: recoveryContent,
            images: Dictionary(uniqueKeysWithValues: photoAttachments.map { ($0.id, $0.data) })
        )
    }

    /// Saves and waits for it, right before a request that must not be repeated blindly.
    private func storeRecoveryDraft() async {
        await recovery.store(recoveryDraft)
    }

    private func restoreRecoveredDraft() {
        isLoadingPhotoAttachments = true
        Task {
            defer { isLoadingPhotoAttachments = false }
            await recovery.restore { content, photos in
                if let language = content.selectedLanguage {
                    selectedLanguage.wrappedValue = language
                }
                if let customSlug = content.customSlug {
                    slug.edit(customSlug)
                }
                allowLlmTranslation = content.allowLlmTranslation
                workflow.restore(content.identity, mediumURLs: content.mediumURLs)
                photoAttachments = photos
                show(content.text)
            }
        }
    }

    /// Runs what the person just asked for, tied to the account this editor was opened with.
    private func perform(_ action: @escaping @MainActor () async -> Void) {
        if let accountID = recovery.accountID, RecoveryAccount.currentID != accountID {
            errorMessage = ArticleErrorMessage.message(for: ServiceResponseError.notAuthenticated)
            return
        }
        let binding = AuthRequestCredentialBinding.currentSession()
        Task {
            await AuthRequestCredentialBinding.$current.withValue(binding, operation: action)
        }
    }

    private func complete() {
        recovery.finish()
        didCallComplete = true
        onComplete()
        dismiss()
    }

    private func saveConflictCopy() async {
        isSaving = true
        defer { isSaving = false }
        let snapshot = currentSnapshot
        let copy = await workflow.saveCopy(snapshot.draftText, beforeSending: storeRecoveryDraft)
        switch copy.response {
        case .success:
            commitSave(of: snapshot)
            if !copy.hasAllImages {
                errorMessage = NSLocalizedString(
                    "article.conflict.copyImagesFailed",
                    comment: "Some images are missing from the copied draft"
                )
            }
        case let .failure(message):
            errorMessage = message
        case .conflict:
            break
        }
    }

    private func reloadConflictingDraft() async {
        guard let id = workflow.storedDraftID else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            guard let text = try await workflow.load(id: id) else {
                errorMessage = NSLocalizedString("article.draft.notFound", comment: "Article draft not found")
                return
            }
            show(text)
            photoAttachments = []
            recordCurrentBaseline()
            recovery.save(nil)
        } catch {
            errorMessage = ArticleErrorMessage.message(for: error)
        }
    }

    private func initialize(with seed: ArticleEditSeed) {
        title = seed.title
        content = seed.content
        tags = seed.tags
        slug.titleDidChange(seed.title)
        if let seedLanguage = seed.language, !seedLanguage.isEmpty {
            language = seedLanguage
            didSelectLanguageManually = true
        } else {
            detectLanguageFromCurrentDraft()
        }
        if let seedAllowLlmTranslation = seed.allowLlmTranslation {
            allowLlmTranslation = seedAllowLlmTranslation
        }
    }

    @discardableResult
    private func saveDraft(allowDuringPhotoUpload: Bool = false) async -> ArticleDraftSaveResult {
        let canStart = allowDuringPhotoUpload
            ? operationGate.canStartSaveDraftForMedia
            : operationGate.canStartSaveDraft
        guard canStart else { return .blocked }
        let submittedSnapshot = currentSnapshot
        let outcome = await mutationCoordinator.save(
            snapshot: submittedSnapshot,
            currentSnapshot: { self.currentSnapshot },
            operation: {
                isSaving = true
                defer { isSaving = false }
                return await workflow.save(submittedSnapshot.draftText, beforeSending: storeRecoveryDraft)
            }
        )
        return applySaveOutcome(outcome, snapshot: submittedSnapshot)
    }

    @discardableResult
    private func ensureDraftForMedia() async -> String? {
        if workflow.hasStoredDraft {
            return workflow.identity.uuid
        }
        switch await saveDraft(allowDuringPhotoUpload: true) {
        case .saved:
            return workflow.identity.uuid
        case .blocked:
            errorMessage = NSLocalizedString("article.saveFailed", comment: "Article save failed")
            return nil
        case .stale, .conflict, .failed:
            return nil
        }
    }

    private func publish() async {
        guard operationGate.canStartPublish else { return }
        if isEditingPublishedArticle {
            await updatePublishedArticle()
            return
        }
        let submittedSnapshot = currentSnapshot
        let outcome = await mutationCoordinator.publish(
            snapshot: submittedSnapshot,
            currentSnapshot: { self.currentSnapshot },
            saveDraft: {
                isPublishing = true
                return await workflow.save(submittedSnapshot.draftText, beforeSending: storeRecoveryDraft)
            },
            publishDraft: { draft in
                defer { isPublishing = false }
                return await workflow.publish(
                    draft,
                    snapshot: submittedSnapshot,
                    beforeSending: storeRecoveryDraft
                )
            }
        )

        switch outcome {
        case .blocked:
            return
        case .stale:
            isPublishing = false
            errorMessage = NSLocalizedString(
                "article.error.changedDuringOperation",
                comment: "Article changed during operation"
            )
        case let .current(response):
            isPublishing = false
            switch response {
            case .published:
                NotificationCenter.default.post(name: Notification.Name("RefreshTimeline"), object: nil)
                complete()
            case let .failed(message):
                errorMessage = message
            case .conflict:
                break // The conflict dialog asks what to do.
            case .staleAfterSave:
                errorMessage = NSLocalizedString(
                    "article.error.changedDuringOperation",
                    comment: "Article changed during operation"
                )
            }
        }
    }

    private func updatePublishedArticle() async {
        guard let target = seed?.publishedArticleTarget else { return }
        let submittedSnapshot = currentSnapshot
        let outcome = await mutationCoordinator.update(
            snapshot: submittedSnapshot,
            currentSnapshot: { self.currentSnapshot },
            operation: {
                isPublishing = true
                defer { isPublishing = false }
                return await requestUpdateArticle(
                    id: target.articleId,
                    snapshot: submittedSnapshot
                )
            }
        )

        switch outcome {
        case .blocked:
            return
        case .stale:
            errorMessage = NSLocalizedString(
                "article.error.changedDuringOperation",
                comment: "Article changed during operation"
            )
        case let .current(response):
            switch response {
            case .success:
                NotificationCenter.default.post(name: Notification.Name("RefreshTimeline"), object: nil)
                complete()
            case let .failure(message):
                errorMessage = message
            case .conflict:
                break // Published articles have no revisions.
            }
        }
    }

    private func requestUpdateArticle(
        id: String,
        snapshot: ArticleEditorSnapshot
    ) async -> ArticleMutationResponse<Void> {
        do {
            let response = try await apolloClient.perform(
                mutation: HackersPub.UpdateArticleMutation(
                    articleId: id,
                    title: snapshot.title,
                    content: snapshot.content,
                    tags: snapshot.tags,
                    language: snapshot.language,
                    allowLlmTranslation: snapshot.allowLlmTranslation,
                    media: .none
                )
            )
            if let error = response.errors?.first {
                return .failure(ArticleErrorMessage.message(for: error))
            }
            if response.data?.updateArticle.asUpdateArticlePayload?.article != nil {
                return .success(())
            }
            if let invalid = response.data?.updateArticle.asInvalidInputError {
                return .failure(ArticleInvalidInputMessage.localizedMessage(for: invalid.inputPath))
            }
            return .failure(NSLocalizedString("article.updateFailed", comment: "Article update failed"))
        } catch {
            return .failure(ArticleErrorMessage.message(for: error))
        }
    }

    private func applySaveOutcome(
        _ outcome: RevisionedOperationResult<ArticleMutationResponse<ArticleSavedDraft>>,
        snapshot: ArticleEditorSnapshot
    ) -> ArticleDraftSaveResult {
        switch outcome {
        case .blocked:
            return .blocked
        case .stale:
            errorMessage = NSLocalizedString(
                "article.error.changedDuringOperation",
                comment: "Article changed during operation"
            )
            return .stale
        case let .current(response):
            switch response {
            case let .success(savedDraft):
                commitSave(of: snapshot)
                return .saved(savedDraft.id)
            case let .failure(message):
                errorMessage = message
                return .failed
            case .conflict:
                return .conflict
            }
        }
    }

    /// What was saved no longer needs a recovery file. Later edits belong to the stored draft.
    private func commitSave(of snapshot: ArticleEditorSnapshot) {
        tags = snapshot.tags
        tagInput = ""
        recordPersistedDraftBaseline(snapshot)
        if let id = workflow.identity.id {
            recovery.move(to: .articleDraft(id: id))
        }
        recovery.save(recoveryDraft)
    }

    private func recordCurrentBaseline() {
        changeTracker.recordBaseline(currentSnapshot)
    }

    private func recordPersistedDraftBaseline(_ snapshot: ArticleEditorSnapshot) {
        changeTracker.recordBaseline(
            ArticleEditorSnapshot(
                title: snapshot.title,
                content: snapshot.content,
                tags: snapshot.tags,
                slug: snapshot.slug,
                language: snapshot.language,
                allowLlmTranslation: snapshot.allowLlmTranslation,
                pendingPhotos: [],
                publishedMediumIDs: []
            )
        )
    }

    private func requestClose() {
        guard !isBusy else { return }
        if hasChanges {
            showDiscardConfirmation = true
        } else {
            recovery.finish()
            dismiss()
        }
    }

    private func handleTitleChange(_ newValue: String) {
        slug.titleDidChange(newValue)
        detectLanguageFromCurrentDraft()
    }

    private func detectLanguageFromCurrentDraft() {
        guard !didSelectLanguageManually else { return }
        if let detected = ComposeLanguageDetector.detect(in: title + "\n\n" + content) {
            language = detected
        }
    }

    private func loadPhotoAttachments(from items: [PhotosPickerItem]) async {
        defer { selectedPhotoItems = [] }
        guard photoUploadCoordinator.requestAttachmentMutation() else { return }
        let capacity = remainingPhotoCapacity
        guard capacity > 0 else { return }

        isLoadingPhotoAttachments = true
        defer { isLoadingPhotoAttachments = false }

        for item in items.prefix(capacity) {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw MediumUploadError.invalidImage
                }
                let photo = try await PreparedPhoto.prepare(data)
                photoAttachments.append(ArticlePhotoAttachment(data: photo.data, image: photo.thumbnail))
            } catch {
                errorMessage = ArticleErrorMessage.message(for: error)
            }
        }
    }

    private func uploadPhotoAttachments() async {
        guard !photoAttachments.isEmpty else { return }

        _ = await photoUploadCoordinator.run {
            isUploadingPhotoAttachments = true
            defer { isUploadingPhotoAttachments = false }
            await performPhotoUploadAttachments()
        }
    }

    private func performPhotoUploadAttachments() async {
        if !isEditingPublishedArticle {
            guard await ensureDraftForMedia() != nil else { return }
        }

        do {
            let attachmentsToUpload = photoAttachments
            var uploadQueue = ArticlePhotoUploadQueue(
                attachmentIDs: attachmentsToUpload.map(\.id)
            )
            for (index, attachment) in attachmentsToUpload.enumerated() {
                try photoUploadCoordinator.startPhoto(index + 1, of: attachmentsToUpload.count)
                let mediumID = try await ArticlePhotoAttachmentUploadCache.resolveMediumID(
                    for: attachment,
                    currentAttachments: { photoAttachments },
                    cacheMediumID: { id, uploadedMediumID in
                        if let currentIndex = photoAttachments.firstIndex(where: { $0.id == id }) {
                            photoAttachments[currentIndex].uploadedMediumID = uploadedMediumID
                        }
                    },
                    upload: { data in
                        let medium = try await photoUploadCoordinator.transfer {
                            try await MediumUploadService.shared.uploadImageData(data)
                        }
                        workflow.didUpload(medium)
                        return medium.id
                    }
                )
                let key = mediumID
                if !isEditingPublishedArticle {
                    try await workflow.attachMedium(mediumID, key: key)
                    insertMarkdownImage(alt: attachment.alt, key: key)
                } else {
                    guard let target = seed?.publishedArticleTarget else {
                        throw MediumUploadError.missingPayload(.articleSource)
                    }
                    try await attachPublishedArticleMedium(
                        target: target,
                        mediumId: mediumID,
                        key: key,
                        attach: articleSourceMediumDispatcher.attach,
                        insertMarkdown: { attachedKey in
                            insertMarkdownImage(alt: attachment.alt, key: attachedKey)
                        }
                    )
                }
                uploadQueue.markSucceeded(attachment.id)
                photoAttachments.removeAll { !uploadQueue.isPending($0.id) }
            }
        } catch let MediumUploadError.invalidInput(inputPath) {
            errorMessage = ArticlePhotoAttachErrorMessage.localizedMessage(for: inputPath)
        } catch is CancellationError where photoUploadCoordinator.isCancelling {
            // The remaining photos stay in the editor.
        } catch {
            errorMessage = ArticleErrorMessage.message(for: error)
        }
    }

    private func insertMarkdownImage(alt: String, key: String) {
        let escapedAlt = alt
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "]", with: "\\]")
        let imageMarkdown = "![\(escapedAlt)](hp-medium:\(key))"
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            content = imageMarkdown
        } else {
            content += "\n\n\(imageMarkdown)"
        }
        detectLanguageFromCurrentDraft()
    }

    nonisolated static func generateSlug(_ title: String) -> String {
        title
            .lowercased()
            .replacingOccurrences(of: "[^\\p{L}\\p{N}\\s-]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: "-", options: .regularExpression)
            .replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
            .prefix(128)
            .description
    }
}
