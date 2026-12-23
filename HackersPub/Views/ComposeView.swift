import PhotosUI
import SwiftUI

struct ComposeView: View {
    private struct PhotoAttachmentEditorTarget: Identifiable {
        let id: PendingPhotoAttachment.ID
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: ComposeModel
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var editingPhotoAttachment: PhotoAttachmentEditorTarget?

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
                if model.quotedPostId != nil {
                    ComposeQuotedPostSection(
                        post: model.quotedPost,
                        isLoading: model.isLoadingQuotedPost,
                        didFailToLoad: model.didFailToLoadQuotedPost
                    )
                }

                Picker(
                    NSLocalizedString("compose.mode.edit", comment: "Mode picker"),
                    selection: $model.isPreviewing
                ) {
                    Text(NSLocalizedString("compose.mode.edit", comment: "Edit mode")).tag(false)
                    Text(NSLocalizedString("compose.mode.preview", comment: "Preview mode")).tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.top, 8)

                ZStack {
                    if model.isPreviewing {
                        ComposePreviewPane(content: model.content)
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    } else {
                        ComposeEditorPane(model: model)
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: model.isPreviewing)

                if !model.photoAttachments.isEmpty || model.isLoadingPhotos {
                    ComposePhotoAttachmentsSection(
                        attachments: $model.photoAttachments,
                        isLoading: model.isLoadingPhotos,
                        isDisabled: model.isBusy,
                        onEdit: { editingPhotoAttachment = PhotoAttachmentEditorTarget(id: $0) },
                        onDelete: model.removePhoto
                    )
                }

                Divider()

                ComposeSettingsSection(model: model)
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
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: requestDismiss) {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(NSLocalizedString("compose.cancel", comment: "Cancel button"))
                    .disabled(model.isBusy)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    PhotosPicker(
                        selection: $selectedPhotoItems,
                        maxSelectionCount: max(1, model.remainingPhotoCapacity),
                        matching: .images
                    ) {
                        Image(systemName: "photo.badge.plus")
                    }
                    .accessibilityLabel(NSLocalizedString("compose.photos.add", comment: "Add photos button"))
                    .disabled(!model.isEditable || model.remainingPhotoCapacity == 0)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(action: { publish() }) {
                        Label(NSLocalizedString("compose.post", comment: "Post button"), systemImage: "paperplane")
                            .labelStyle(.iconOnly)
                    }
                    .accessibilityLabel(NSLocalizedString("compose.post", comment: "Post button"))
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
            .overlay {
                if model.isSubmitting {
                    ProgressView()
                        .padding()
                        .background(.regularMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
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
