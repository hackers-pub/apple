import Foundation

/// What the editor may start. Only publishing needs a title: a draft without one is stored as it is
/// and listed as untitled.
struct ArticleEditorOperationGate {
    let hasValidTitle: Bool
    let hasContent: Bool
    let isLoading: Bool
    let isSaving: Bool
    let isPublishing: Bool
    let isLoadingPhotoAttachments: Bool
    let isUploadingPhotoAttachments: Bool

    init(
        hasValidTitle: Bool,
        hasContent: Bool = true,
        isLoading: Bool = false,
        isSaving: Bool = false,
        isPublishing: Bool = false,
        isLoadingPhotoAttachments: Bool = false,
        isUploadingPhotoAttachments: Bool = false
    ) {
        self.hasValidTitle = hasValidTitle
        self.hasContent = hasContent
        self.isLoading = isLoading
        self.isSaving = isSaving
        self.isPublishing = isPublishing
        self.isLoadingPhotoAttachments = isLoadingPhotoAttachments
        self.isUploadingPhotoAttachments = isUploadingPhotoAttachments
    }

    init(hasValidTitle: Bool, isBusy: Bool) {
        self.init(
            hasValidTitle: hasValidTitle,
            isLoading: isBusy,
            isSaving: isBusy,
            isPublishing: isBusy,
            isLoadingPhotoAttachments: isBusy,
            isUploadingPhotoAttachments: isBusy
        )
    }

    private var isBusyExcludingPhotoUpload: Bool {
        isLoading || isSaving || isPublishing || isLoadingPhotoAttachments
    }

    private var isBusy: Bool {
        isBusyExcludingPhotoUpload || isUploadingPhotoAttachments
    }

    var canStartSaveDraft: Bool {
        hasContent && !isBusy
    }

    var canStartSaveDraftForMedia: Bool {
        !isBusyExcludingPhotoUpload
    }

    var canStartPublish: Bool {
        hasValidTitle && !isBusy
    }
}
