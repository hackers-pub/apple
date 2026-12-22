@preconcurrency import Apollo
import struct Markdown.Document
import struct Markdown.HTMLFormatter
import NaturalLanguage
import PhotosUI
import SwiftUI

struct ArticleEditorView: View {
    static let maximumPhotoAttachmentCount = ArticlePhotoCapacityPolicy.maximumAttachmentCount

    @Environment(\.dismiss) private var dismiss
    let draftId: String?
    let seed: ArticleEditSeed?
    let onComplete: () -> Void
    private let articleSourceMediumDispatcher: ArticleSourceMediumDispatcher

    @State private var title = ""
    @State private var content = ""
    @State private var tags: [String] = []
    @State private var tagInput = ""
    @State private var savedDraftId: String?
    @State private var savedDraftUUID: String?
    @State private var slug = ""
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
        onComplete: @escaping () -> Void = {}
    ) {
        self.draftId = draftId
        self.seed = seed
        self.articleSourceMediumDispatcher = articleSourceMediumDispatcher
        self.onComplete = onComplete
    }

    private var htmlContent: String {
        HTMLStyles.wrapHTML(
            HTMLFormatter.format(Document(parsing: content)),
            css: HTMLStyles.composePreviewCSS
        )
    }

    private var isBusy: Bool {
        isLoading || isSaving || isPublishing || isLoadingPhotoAttachments || isUploadingPhotoAttachments
    }

    private var hasValidTitle: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var operationGate: ArticleEditorOperationGate {
        ArticleEditorOperationGate(
            hasValidTitle: hasValidTitle,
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
            slug: slug,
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

    private var canAttachMedia: Bool {
        hasValidTitle && !isBusy
    }

    private var isEditingPublishedArticle: Bool {
        seed != nil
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

    private let availableLocales = ComposeLanguageCatalog.codes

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
                        slug: $slug,
                        language: selectedLanguage,
                        allowLlmTranslation: $allowLlmTranslation,
                        availableLocales: availableLocales,
                        showsSlug: !isEditingPublishedArticle,
                        actionTitle: isEditingPublishedArticle
                            ? NSLocalizedString("article.update", comment: "Update article")
                            : NSLocalizedString("article.publish", comment: "Publish"),
                        isPublishing: isPublishing,
                        isDisabled: isBusy,
                        onCancel: {
                            withAnimation(.snappy(duration: 0.28)) {
                                showPublishOptions = false
                            }
                        },
                        onPublish: {
                            Task {
                                await publish()
                            }
                        }
                    )
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .trailing).combined(with: .opacity)
                    ))
                } else {
                    VStack(spacing: 0) {
                        Picker("", selection: $showPreview) {
                            Text(NSLocalizedString("compose.mode.edit", comment: "Edit mode")).tag(false)
                            Text(NSLocalizedString("compose.mode.preview", comment: "Preview mode")).tag(true)
                        }
                        .pickerStyle(.segmented)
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
                                        onTitleChange: handleTitleChange
                                    )

                                    ArticlePhotoAttachmentEditor(
                                        attachments: $photoAttachments,
                                        isLoading: isLoadingPhotoAttachments,
                                        isUploading: isUploadingPhotoAttachments,
                                        canAttachMedia: canAttachMedia,
                                        requiresTitle: !hasValidTitle,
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
                                            Task {
                                                await uploadPhotoAttachments()
                                            }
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
                    .transition(.asymmetric(
                        insertion: .move(edge: .leading).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
                    .disabled(isBusy)
                }
            }
            .background(Color(.systemGroupedBackground))
            .animation(.snappy(duration: 0.28), value: showPublishOptions)
            .navigationTitle(showPublishOptions ? publishOptionsTitle : navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        if showPublishOptions {
                            withAnimation(.snappy(duration: 0.28)) {
                                showPublishOptions = false
                            }
                        } else {
                            requestClose()
                        }
                    } label: {
                        Image(systemName: showPublishOptions ? "chevron.left" : "xmark")
                    }
                    .accessibilityLabel(NSLocalizedString("common.cancel", comment: "Cancel"))
                    .disabled(isBusy)
                }
                if !showPublishOptions {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if !isEditingPublishedArticle {
                            Button {
                                Task {
                                    await saveDraft()
                                }
                            } label: {
                                if isSaving {
                                    ProgressView()
                                } else {
                                    Image(systemName: "tray.and.arrow.down")
                                }
                            }
                            .accessibilityLabel(NSLocalizedString("article.saveDraft", comment: "Save draft"))
                            .disabled(!canSaveDraft)
                        }

                        Button {
                            detectLanguageFromCurrentDraft()
                            if isEditingPublishedArticle {
                                withAnimation(.snappy(duration: 0.28)) {
                                    showPublishOptions = true
                                }
                            } else if savedDraftId == nil {
                                Task {
                                    if case .saved = await saveDraft() {
                                        withAnimation(.snappy(duration: 0.28)) {
                                            showPublishOptions = true
                                        }
                                    }
                                }
                            } else {
                                withAnimation(.snappy(duration: 0.28)) {
                                    showPublishOptions = true
                                }
                            }
                        } label: {
                            Image(systemName: "paperplane")
                        }
                        .accessibilityLabel(
                            isEditingPublishedArticle
                                ? NSLocalizedString("article.update", comment: "Update article")
                                : NSLocalizedString("article.publish", comment: "Publish")
                        )
                        .disabled(!canOpenPublishOptions)
                    }
                }
            }
            .task {
                await initialize()
            }
            .onChange(of: selectedPhotoItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                guard hasValidTitle else {
                    selectedPhotoItems = []
                    errorMessage = NSLocalizedString(
                        "article.photos.titleRequired",
                        comment: "Article title required before adding photos"
                    )
                    return
                }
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
                        Task {
                            if case .saved = await saveDraft() {
                                onComplete()
                                dismiss()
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
    }

    private var publishOptionsTitle: String {
        isEditingPublishedArticle
            ? NSLocalizedString("article.updateOptions", comment: "Update article options")
            : NSLocalizedString("article.publishOptions", comment: "Publish article options")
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
        draftLoadFailure = nil
        if let seed {
            initialize(with: seed)
            return
        }

        guard let draftId else {
            recordCurrentBaseline()
            return
        }
        isLoading = true
        defer { isLoading = false }

        do {
            let response = try await apolloClient.fetch(query: HackersPub.ArticleDraftQuery(id: draftId), cachePolicy: .networkOnly)
            switch ArticleDraftLoadOutcome.resolve(
                hasResponseErrors: response.errors?.isEmpty == false,
                hasDraft: response.data?.articleDraft != nil
            ) {
            case .failed:
                draftLoadFailure = .failed
                return
            case .notFound:
                draftLoadFailure = .notFound
                return
            case .loaded:
                break
            }
            guard let draft = response.data?.articleDraft else {
                draftLoadFailure = .failed
                return
            }
            title = draft.title
            content = draft.content
            tags = draft.tags
            savedDraftId = draft.id
            savedDraftUUID = draft.uuid
            slug = Self.generateSlug(draft.title)
            detectLanguageFromCurrentDraft()
            recordCurrentBaseline()
        } catch {
            draftLoadFailure = .failed
        }
    }

    private func initialize(with seed: ArticleEditSeed) {
        title = seed.title
        content = seed.content
        tags = seed.tags
        savedDraftId = nil
        savedDraftUUID = nil
        slug = Self.generateSlug(seed.title)
        if let seedLanguage = seed.language, !seedLanguage.isEmpty {
            language = seedLanguage
            didSelectLanguageManually = true
        } else {
            detectLanguageFromCurrentDraft()
        }
        if let seedAllowLlmTranslation = seed.allowLlmTranslation {
            allowLlmTranslation = seedAllowLlmTranslation
        }
        recordCurrentBaseline()
    }

    @discardableResult
    private func saveDraft(allowDuringPhotoUpload: Bool = false) async -> ArticleDraftSaveResult {
        let canStart = allowDuringPhotoUpload
            ? operationGate.canStartSaveDraftForMedia
            : operationGate.canStartSaveDraft
        guard canStart else { return .blocked }
        let submittedSnapshot = currentSnapshot
        let submittedDraftID = savedDraftId
        let outcome = await mutationCoordinator.save(
            snapshot: submittedSnapshot,
            currentSnapshot: { self.currentSnapshot },
            operation: {
                isSaving = true
                defer { isSaving = false }
                return await requestSaveDraft(snapshot: submittedSnapshot, draftID: submittedDraftID)
            }
        )
        return applySaveOutcome(outcome, snapshot: submittedSnapshot)
    }

    @discardableResult
    private func ensureDraftForMedia() async -> String? {
        guard case .ready = ArticleMediaDraftPreparation.prepare(
            title: title,
            content: content
        ) else {
            errorMessage = NSLocalizedString(
                "article.photos.titleRequired",
                comment: "Article title required before adding photos"
            )
            return nil
        }
        if let savedDraftUUID {
            return savedDraftUUID
        }
        switch await saveDraft(allowDuringPhotoUpload: true) {
        case .saved:
            if savedDraftUUID == nil {
                errorMessage = NSLocalizedString("article.saveFailed", comment: "Article save failed")
            }
            return savedDraftUUID
        case .blocked:
            errorMessage = NSLocalizedString("article.saveFailed", comment: "Article save failed")
            return nil
        case .stale, .failed:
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
        let submittedDraftID = savedDraftId
        let outcome = await mutationCoordinator.publish(
            snapshot: submittedSnapshot,
            currentSnapshot: { self.currentSnapshot },
            saveDraft: {
                isPublishing = true
                return await requestSaveDraft(snapshot: submittedSnapshot, draftID: submittedDraftID)
            },
            publishDraft: { draftID in
                defer { isPublishing = false }
                return await requestPublishDraft(id: draftID, snapshot: submittedSnapshot)
            }
        )

        switch outcome {
        case .blocked:
            return
        case let .stale(response):
            isPublishing = false
            applySavedDraftIdentity(from: response)
            errorMessage = NSLocalizedString(
                "article.error.changedDuringOperation",
                comment: "Article changed during operation"
            )
        case let .current(response):
            isPublishing = false
            switch response {
            case let .published(savedDraft):
                applySavedDraftIdentity(savedDraft)
                NotificationCenter.default.post(name: Notification.Name("RefreshTimeline"), object: nil)
                onComplete()
                dismiss()
            case let .failed(message):
                errorMessage = message
            case let .staleAfterSave(savedDraft):
                applySavedDraftIdentity(savedDraft)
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
                onComplete()
                dismiss()
            case let .failure(message):
                errorMessage = message
            }
        }
    }

    private func requestSaveDraft(
        snapshot: ArticleEditorSnapshot,
        draftID: String?
    ) async -> ArticleMutationResponse<ArticleSavedDraft> {
        do {
            let response = try await apolloClient.perform(
                mutation: HackersPub.SaveArticleDraftMutation(
                    title: snapshot.title,
                    content: snapshot.content,
                    tags: snapshot.tags,
                    id: draftID.map(GraphQLNullable.some) ?? .none,
                    uuid: .none,
                    revision: .none
                )
            )
            if let error = response.errors?.first {
                return .failure(error.localizedDescription)
            }
            if let payload = response.data?.saveArticleDraft.asSaveArticleDraftPayload {
                return .success(ArticleSavedDraft(id: payload.draft.id, uuid: payload.draft.uuid))
            }
            if let invalid = response.data?.saveArticleDraft.asInvalidInputError {
                return .failure(ArticleInvalidInputMessage.localizedMessage(for: invalid.inputPath))
            }
            return .failure(NSLocalizedString("article.saveFailed", comment: "Article save failed"))
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    private func requestPublishDraft(
        id: String,
        snapshot: ArticleEditorSnapshot
    ) async -> ArticleMutationResponse<Void> {
        do {
            let response = try await apolloClient.perform(
                mutation: HackersPub.PublishArticleDraftMutation(
                    id: id,
                    slug: snapshot.slug,
                    language: snapshot.language,
                    allowLlmTranslation: .some(snapshot.allowLlmTranslation),
                    revision: .none
                )
            )
            if let error = response.errors?.first {
                return .failure(error.localizedDescription)
            }
            if response.data?.publishArticleDraft.asPublishArticleDraftPayload?.article != nil {
                return .success(())
            }
            if let invalid = response.data?.publishArticleDraft.asInvalidInputError {
                return .failure(ArticleInvalidInputMessage.localizedMessage(for: invalid.inputPath))
            }
            return .failure(NSLocalizedString("article.publishFailed", comment: "Article publish failed"))
        } catch {
            return .failure(error.localizedDescription)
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
                return .failure(error.localizedDescription)
            }
            if response.data?.updateArticle.asUpdateArticlePayload?.article != nil {
                return .success(())
            }
            if let invalid = response.data?.updateArticle.asInvalidInputError {
                return .failure(ArticleInvalidInputMessage.localizedMessage(for: invalid.inputPath))
            }
            return .failure(NSLocalizedString("article.updateFailed", comment: "Article update failed"))
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    private func applySaveOutcome(
        _ outcome: RevisionedOperationResult<ArticleMutationResponse<ArticleSavedDraft>>,
        snapshot: ArticleEditorSnapshot
    ) -> ArticleDraftSaveResult {
        switch outcome {
        case .blocked:
            return .blocked
        case let .stale(response):
            if case let .success(savedDraft) = response {
                applySavedDraftIdentity(savedDraft)
            }
            errorMessage = NSLocalizedString(
                "article.error.changedDuringOperation",
                comment: "Article changed during operation"
            )
            return .stale
        case let .current(response):
            switch response {
            case let .success(savedDraft):
                applySavedDraftIdentity(savedDraft)
                tags = snapshot.tags
                tagInput = ""
                recordPersistedDraftBaseline(snapshot)
                return .saved(savedDraft.id)
            case let .failure(message):
                errorMessage = message
                return .failed
            }
        }
    }

    private func applySavedDraftIdentity(_ savedDraft: ArticleSavedDraft) {
        savedDraftId = savedDraft.id
        savedDraftUUID = savedDraft.uuid
    }

    private func applySavedDraftIdentity(from response: ArticlePublishWorkflowResponse) {
        switch response {
        case let .published(savedDraft), let .staleAfterSave(savedDraft):
            applySavedDraftIdentity(savedDraft)
        case .failed:
            break
        }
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
            dismiss()
        }
    }

    private func handleTitleChange(_ newValue: String) {
        slug = Self.generateSlug(newValue)
        detectLanguageFromCurrentDraft()
    }

    private func detectLanguageFromCurrentDraft() {
        guard !didSelectLanguageManually else { return }
        let text = [title, content]
            .joined(separator: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let languageCode = recognizer.dominantLanguage?.rawValue else { return }
        if availableLocales.contains(languageCode) {
            language = languageCode
        } else {
            let baseLanguage = String(languageCode.prefix(2))
            if availableLocales.contains(baseLanguage) {
                language = baseLanguage
            }
        }
    }

    private func loadPhotoAttachments(from items: [PhotosPickerItem]) async {
        defer { selectedPhotoItems = [] }
        guard photoUploadCoordinator.requestAttachmentMutation() else { return }
        guard hasValidTitle else {
            errorMessage = NSLocalizedString(
                "article.photos.titleRequired",
                comment: "Article title required before adding photos"
            )
            return
        }
        let capacity = remainingPhotoCapacity
        guard capacity > 0 else { return }

        isLoadingPhotoAttachments = true
        defer { isLoadingPhotoAttachments = false }

        for item in items.prefix(capacity) {
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = ImagePayloadPolicy.decodedThumbnail(from: data)
                else {
                    throw MediumUploadError.invalidImage
                }
                photoAttachments.append(ArticlePhotoAttachment(data: data, image: image))
            } catch {
                errorMessage = error.localizedDescription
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

    // swiftlint:disable:next cyclomatic_complexity function_body_length
    private func performPhotoUploadAttachments() async {
        let draftId: String?
        if isEditingPublishedArticle {
            draftId = nil
        } else {
            draftId = await ensureDraftForMedia()
            guard draftId != nil else { return }
        }

        do {
            let attachmentsToUpload = photoAttachments
            var uploadQueue = ArticlePhotoUploadQueue(
                attachmentIDs: attachmentsToUpload.map(\.id)
            )
            for attachment in attachmentsToUpload {
                let mediumID = try await ArticlePhotoAttachmentUploadCache.resolveMediumID(
                    for: attachment,
                    currentAttachments: { photoAttachments },
                    cacheMediumID: { id, uploadedMediumID in
                        if let currentIndex = photoAttachments.firstIndex(where: { $0.id == id }) {
                            photoAttachments[currentIndex].uploadedMediumID = uploadedMediumID
                        }
                    },
                    upload: { data in
                        try await MediumUploadService.shared.uploadImageData(data).id
                    }
                )
                let key = mediumID
                if let draftId {
                    let attachedKey: String
                    let response = try await apolloClient.perform(
                        mutation: HackersPub.AttachArticleDraftMediumMutation(
                            draftId: draftId,
                            mediumId: mediumID,
                            key: .some(key)
                        )
                    )
                    if let error = response.errors?.first {
                        throw MediumUploadError.server(error.localizedDescription)
                    }
                    if response.data?.attachArticleDraftMedium.asAttachArticleDraftMediumPayload != nil {
                        attachedKey = key
                    } else if let invalid = response.data?.attachArticleDraftMedium.asInvalidInputError {
                        throw MediumUploadError.invalidInput(invalid.inputPath)
                    } else if response.data?.attachArticleDraftMedium.asNotAuthenticatedError != nil {
                        throw MediumUploadError.notAuthenticated
                    } else {
                        throw MediumUploadError.missingPayload("attach")
                    }
                    insertMarkdownImage(alt: attachment.alt, key: attachedKey)
                } else {
                    guard let target = seed?.publishedArticleTarget else {
                        throw MediumUploadError.missingPayload("article source")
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
        } catch {
            errorMessage = error.localizedDescription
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

    static func generateSlug(_ title: String) -> String {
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
