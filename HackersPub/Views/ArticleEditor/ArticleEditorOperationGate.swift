import Foundation

struct ArticleEditorOperationGate {
    let hasValidTitle: Bool
    let isLoading: Bool
    let isSaving: Bool
    let isPublishing: Bool
    let isLoadingPhotoAttachments: Bool
    let isUploadingPhotoAttachments: Bool

    init(
        hasValidTitle: Bool,
        isLoading: Bool = false,
        isSaving: Bool = false,
        isPublishing: Bool = false,
        isLoadingPhotoAttachments: Bool = false,
        isUploadingPhotoAttachments: Bool = false
    ) {
        self.hasValidTitle = hasValidTitle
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
        hasValidTitle && !isBusy
    }

    var canStartSaveDraftForMedia: Bool {
        hasValidTitle && !isBusyExcludingPhotoUpload
    }

    var canStartPublish: Bool {
        hasValidTitle && !isBusy
    }
}
