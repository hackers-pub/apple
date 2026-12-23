import PhotosUI
import SwiftUI

struct ComposeView: View {
    private struct PhotoAttachmentEditorTarget: Identifiable {
        let id: PendingPhotoAttachment.ID
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model: ComposeModel
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var editingPhotoAttachment: PhotoAttachmentEditorTarget?
    @State private var isChoosingLanguage = false
    @State private var contentHeight: CGFloat = 0

    init(
        replyToPostId: String? = nil,
        quotedPostId: String? = nil,
        initialMentions: [String] = [],
        initialContent: String = "",
        services: ComposeServices = .live
    ) {
        _model = State(
            initialValue: ComposeModel(
                replyToPostId: replyToPostId,
                quotedPostId: quotedPostId,
                initialMentions: initialMentions,
                initialContent: initialContent,
                services: services
            )
        )
    }

    private var navigationTitle: String {
        model.replyToPostId != nil
            ? NSLocalizedString("nav.reply", comment: "Reply navigation title")
            : NSLocalizedString("nav.newPost", comment: "New post navigation title")
    }

    /// A phone in landscape. With the keyboard up, only a few lines of height are left.
    private var isShort: Bool {
        verticalSizeClass == .compact
    }

    private var usesSettingsMenu: Bool {
        isShort || dynamicTypeSize.isAccessibilitySize
    }

    private var hasPhotos: Bool {
        !model.photoAttachments.isEmpty || model.isLoadingPhotos
    }

    private var paneTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if model.replyToPostId != nil {
                    ComposeReplyContextStatusView(
                        replyToActor: model.resolvedReplyContext?.authorHandle,
                        errorMessage: model.replyContextErrorMessage,
                        isLoading: model.isLoadingReplyContext,
                        onRetry: model.reloadReplyContext
                    )
                }
                if !isShort {
                    quotedPost
                    ComposeModePicker(isPreviewing: $model.isPreviewing)
                        .padding(.horizontal)
                        .padding(.top, 8)
                }

                // One layout for both orientations, so that rotating keeps the text view and its focus.
                let layout = isShort
                    ? AnyLayout(HStackLayout(spacing: 0))
                    : AnyLayout(VStackLayout(spacing: 0))
                layout {
                    ZStack {
                        if model.isPreviewing {
                            ComposePreviewPane(content: model.content)
                                .transition(paneTransition)
                        } else {
                            ComposeEditorPane(model: model)
                                .transition(paneTransition)
                        }
                    }
                    .animation(.easeInOut(duration: 0.25), value: model.isPreviewing)
                    // In portrait the text gets at least half. Everything else shares the rest and scrolls.
                    .frame(minHeight: isShort ? nil : max(110, contentHeight / 2))

                    if isShort {
                        if model.quotedPostId != nil || hasPhotos {
                            ScrollView {
                                VStack(spacing: 0) {
                                    photos
                                    quotedPost
                                }
                            }
                            .containerRelativeFrame(.horizontal, count: 5, span: 2, spacing: 0)
                        }
                    } else {
                        ViewThatFits(in: .vertical) {
                            photosAndSettings
                            ScrollView {
                                photosAndSettings
                            }
                            .scrollDismissesKeyboard(.interactively)
                        }
                        .layoutPriority(1)
                    }
                }
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { contentHeight = $0 }

                if !model.isSubmitting {
                    ComposePublishBlockerView(blocker: model.publishBlocker)
                        .layoutPriority(1)
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .task(id: model.quotedPostId) {
                await model.loadQuotedPost()
            }
            .task {
                await model.start()
            }
            .onChange(of: model.recoveryAccountID) {
                Task {
                    await model.recoveryAccountDidChange()
                }
            }
            .onChange(of: model.recoveryContent) {
                model.recoveryContentDidChange()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    model.saveRecoveryDraft()
                }
            }
            .onChange(of: model.content) {
                model.contentDidChange()
            }
            .onChange(of: model.selectedTextRange) {
                model.updateMentionSearch()
            }
            .onChange(of: model.isPreviewing) {
                if model.isPreviewing {
                    model.mentionSearch.clear()
                }
            }
            .onChange(of: selectedPhotoItems) { _, newItems in
                addPhotos(newItems)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(
                        NSLocalizedString("compose.cancel", comment: "Cancel button"),
                        systemImage: "xmark",
                        action: requestDismiss
                    )
                    .disabled(model.isBusy)
                }

                if isShort {
                    ToolbarItem(placement: .principal) {
                        ComposeModePicker(isPreviewing: $model.isPreviewing)
                            .fixedSize()
                    }
                }

                if usesSettingsMenu {
                    ToolbarItem(placement: .topBarTrailing) {
                        ComposeSettingsMenu(model: model, onChooseLanguage: chooseLanguage)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    PhotosPicker(
                        selection: $selectedPhotoItems,
                        maxSelectionCount: max(1, model.remainingPhotoCapacity),
                        matching: .images
                    ) {
                        Label(
                            NSLocalizedString("compose.photos.add", comment: "Add photos button"),
                            systemImage: "photo.badge.plus"
                        )
                    }
                    .disabled(!model.isEditable || model.remainingPhotoCapacity == 0)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(
                        NSLocalizedString("compose.post", comment: "Post button"),
                        systemImage: "paperplane"
                    ) {
                        publish()
                    }
                    .keyboardShortcut(.return, modifiers: .command)
                    .accessibilityHint(model.publishBlocker?.message ?? "")
                    .disabled(!model.canPost || model.isBusy)
                }
            }
            .alert(
                NSLocalizedString("compose.error.title", comment: "Error alert title"),
                isPresented: $model.isErrorPresented
            ) {
                Button(NSLocalizedString("compose.error.ok", comment: "OK button")) {
                    model.isErrorPresented = false
                }
            } message: {
                if let errorMessage = model.presentation.errorMessage {
                    Text(errorMessage)
                }
            }
            .alert(
                NSLocalizedString("compose.unconfirmed.title", comment: "The note may have been posted title"),
                isPresented: $model.presentation.showsUnconfirmedDelivery
            ) {
                Button(NSLocalizedString("compose.unconfirmed.keepEditing", comment: "Keep editing button"), role: .cancel) {}
                Button(NSLocalizedString("compose.unconfirmed.postAgain", comment: "Post the note again button")) {
                    publish(confirmingRepeat: true)
                }
            } message: {
                Text(NSLocalizedString("compose.unconfirmed.message", comment: "The note may have been posted"))
            }
            .modifier(
                ComposeRecoveryOfferAlert(
                    isOffered: model.isRecoveryOffered,
                    restore: { model.restoreRecoveredDraft() },
                    discard: model.discardRecoveredDraft
                )
            )
            .sheet(isPresented: $isChoosingLanguage) {
                ComposeLanguagePickerSheet(selection: $model.language)
            }
            .sheet(item: $editingPhotoAttachment) { target in
                if let index = model.photoAttachments.firstIndex(where: { $0.id == target.id }) {
                    ComposePhotoAttachmentDetailsSheet(
                        attachment: $model.photoAttachments[index],
                        onGenerateAltText: {
                            try await model.generateAltText(for: target.id)
                        }
                    )
                }
            }
            .confirmationDialog(
                NSLocalizedString("compose.discard.title", comment: "Discard compose title"),
                isPresented: $model.presentation.showsDiscardConfirmation,
                titleVisibility: .visible
            ) {
                Button(
                    NSLocalizedString("compose.discard.action", comment: "Discard compose action"),
                    role: .destructive
                ) {
                    model.discard()
                    dismiss()
                }
                Button(NSLocalizedString("compose.cancel", comment: "Cancel button"), role: .cancel) {}
            } message: {
                Text(NSLocalizedString("compose.discard.message", comment: "Discard compose message"))
            }
            .interactiveDismissDisabled(model.isDismissalBlocked)
        }
        .overlay {
            if model.isSubmitting {
                ComposeSubmissionProgressView(
                    progress: model.submissionProgress,
                    isCancelling: model.isCancellingUpload,
                    onCancel: model.cancelUpload
                )
            }
        }
        .animation(.default, value: model.isSubmitting)
    }

    @ViewBuilder
    private var quotedPost: some View {
        if model.quotedPostId != nil {
            ComposeQuotedPostSection(
                post: model.quotedPost,
                isLoading: model.isLoadingQuotedPost,
                didFailToLoad: model.didFailToLoadQuotedPost
            )
        }
    }

    @ViewBuilder
    private var photos: some View {
        if hasPhotos {
            ComposePhotoAttachmentsSection(
                attachments: model.photoAttachments,
                isLoading: model.isLoadingPhotos,
                isDisabled: model.isBusy,
                usesRows: isShort,
                onEdit: { editingPhotoAttachment = PhotoAttachmentEditorTarget(id: $0) },
                onDelete: model.removePhoto
            )
        }
    }

    private var photosAndSettings: some View {
        VStack(spacing: 0) {
            photos
            if !usesSettingsMenu {
                Divider()
                ComposeSettingsSection(model: model, onChooseLanguage: chooseLanguage)
            }
        }
    }

    private func chooseLanguage() {
        isChoosingLanguage = true
    }

    private func requestDismiss() {
        if model.requestDismiss() {
            dismiss()
        }
    }

    private func addPhotos(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        selectedPhotoItems = []
        model.addPhotos(
            items.map { item in
                { try await item.loadTransferable(type: Data.self) }
            }
        )
    }

    private func publish(confirmingRepeat: Bool = false) {
        guard let publication = model.publish(confirmingRepeat: confirmingRepeat) else { return }
        Task {
            if await publication.value {
                dismiss()
            }
        }
    }
}
