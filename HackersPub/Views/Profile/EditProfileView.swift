import Foundation
import Kingfisher
import PhotosUI
import SwiftUI

enum ProfileSaveMutationResponse: Equatable {
    case saved
    case failed(String)
}

@MainActor
final class ProfileSaveCoordinator {
    private let gate = RevisionedSingleFlightCoordinator<ProfileEditSnapshot>()

    func save(
        snapshot: ProfileEditSnapshot,
        currentSnapshot: @escaping @MainActor () -> ProfileEditSnapshot,
        operation: @escaping @MainActor () async -> ProfileSaveMutationResponse
    ) async -> RevisionedOperationResult<ProfileSaveMutationResponse> {
        await gate.run(revision: snapshot, currentRevision: currentSnapshot) { _ in
            await operation()
        }
    }
}

enum ProfilePhotoLoadAttempt: Equatable {
    case loaded(Data)
    case failed(String)
}

struct ProfilePhotoLoadToken: Equatable {
    let itemID: String
    let generation: Int
}

enum ProfilePhotoLoadResolution: Equatable {
    case current(ProfilePhotoLoadToken, ProfilePhotoLoadAttempt)
    case stale
}

@MainActor
final class ProfilePhotoLoadCoordinator {
    private var generation = 0
    private var activeItemID: String?
    private var loadTask: Task<ProfilePhotoLoadAttempt, Never>?

    func load(
        itemID: String,
        operation: @escaping @MainActor () async -> ProfilePhotoLoadAttempt
    ) async -> ProfilePhotoLoadResolution {
        generation &+= 1
        let operationGeneration = generation
        let token = ProfilePhotoLoadToken(itemID: itemID, generation: operationGeneration)
        activeItemID = itemID
        loadTask?.cancel()

        let task = Task { await operation() }
        loadTask = task
        let attempt = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }

        guard operationGeneration == generation,
              activeItemID == itemID
        else {
            return .stale
        }
        loadTask = nil
        guard !Task.isCancelled else {
            generation &+= 1
            activeItemID = nil
            return .stale
        }
        return .current(token, attempt)
    }

    @discardableResult
    func applyIfCurrent(
        _ resolution: ProfilePhotoLoadResolution,
        apply: @MainActor (ProfilePhotoLoadAttempt) -> Void
    ) -> Bool {
        guard case let .current(token, attempt) = resolution,
              token.generation == generation,
              token.itemID == activeItemID
        else {
            return false
        }
        apply(attempt)
        return true
    }

    func invalidate() {
        generation &+= 1
        activeItemID = nil
        loadTask?.cancel()
        loadTask = nil
    }
}

enum ProfileEditCloseRoute: Equatable {
    case dismiss
    case confirmDiscard
    case blocked

    static func resolve(hasChanges: Bool, isBusy: Bool) -> Self {
        if isBusy {
            return .blocked
        }
        return hasChanges ? .confirmDiscard : .dismiss
    }
}

@MainActor
enum ProfileAvatarMediumCache {
    static func resolveMediumID(
        for data: Data,
        selectedAvatarData: @MainActor () -> Data?,
        cachedMediumID: @MainActor () -> String?,
        cacheMediumID: @MainActor (String) -> Void,
        upload: @MainActor (Data) async throws -> String
    ) async throws -> String {
        if let cached = cachedMediumID(), selectedAvatarData() == data {
            return cached
        }
        let uploadedID = try await upload(data)
        if selectedAvatarData() == data {
            cacheMediumID(uploadedID)
        }
        return uploadedID
    }
}

struct EditProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthManager.self) private var authManager

    let onSaved: () -> Void

    @State private var model: EditProfileModel
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var selectedAvatarImage: UIImage?
    @State private var isLoadingPhoto = false
    @State private var isClosing = false
    @State private var showDiscardConfirmation = false
    @State private var photoLoadCoordinator = ProfilePhotoLoadCoordinator()

    init(
        account: HackersPub.ViewerQuery.Data.Viewer,
        services: EditProfileServices = .live,
        onSaved: @escaping () -> Void = {}
    ) {
        self.onSaved = onSaved
        _model = State(initialValue: EditProfileModel(account: account, services: services))
    }

    private var isBusy: Bool {
        model.isSaving || isLoadingPhoto || isClosing
    }

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case let .failed(message):
                ContentUnavailableView {
                    Label(
                        NSLocalizedString("profile.edit.loadFailed", comment: "The current profile could not be loaded"),
                        systemImage: "exclamationmark.triangle"
                    )
                } description: {
                    Text(message)
                } actions: {
                    Button(NSLocalizedString("common.retry", comment: "Retry button")) {
                        Task {
                            await model.load()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            case .ready:
                form
            }
        }
        .task {
            await model.load()
        }
        .navigationTitle(NSLocalizedString("profile.edit.title", comment: "Edit profile navigation title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(NSLocalizedString("common.cancel", comment: "Cancel"), role: .cancel, action: requestClose)
                    .disabled(isBusy)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    Task {
                        await save()
                    }
                } label: {
                    if model.isSaving || isClosing {
                        ProgressView()
                    } else {
                        Text(NSLocalizedString("profile.edit.save", comment: "Save profile button"))
                    }
                }
                .disabled(!model.canSave || isBusy)
            }
        }
        .overlay {
            if isLoadingPhoto {
                ProgressView()
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .onChange(of: selectedPhoto) { _, item in
            Task {
                await loadPhoto(item)
            }
        }
        .alert(NSLocalizedString("profile.edit.error.title", comment: "Edit profile error title"), isPresented: errorBinding) {
            Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {
                model.errorMessage = nil
            }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .confirmationDialog(
            NSLocalizedString("profile.edit.discard.title", comment: "Discard profile changes title"),
            isPresented: $showDiscardConfirmation,
            titleVisibility: .visible
        ) {
            Button(
                NSLocalizedString("profile.edit.discard.action", comment: "Discard profile changes"),
                role: .destructive
            ) {
                dismiss()
            }
            Button(NSLocalizedString("common.cancel", comment: "Cancel"), role: .cancel) {}
        } message: {
            Text(NSLocalizedString("profile.edit.discard.message", comment: "Unsaved profile changes message"))
        }
        .interactiveDismissDisabled(model.hasChanges || isBusy)
    }

    private var form: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    avatarPreview

                    PhotosPicker(
                        selection: $selectedPhoto,
                        matching: .images,
                        photoLibrary: .shared()
                    ) {
                        Label(
                            NSLocalizedString("profile.edit.avatar.choose", comment: "Choose avatar button"),
                            systemImage: "photo"
                        )
                    }
                    .disabled(isBusy)

                    if model.draft.avatarData != nil {
                        Button(
                            NSLocalizedString(
                                "profile.edit.avatar.discard",
                                comment: "Discard selected avatar button"
                            ),
                            role: .destructive,
                            action: discardSelectedAvatar
                        )
                        .disabled(isBusy)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            } header: {
                Text(NSLocalizedString("profile.edit.avatar", comment: "Avatar section header"))
            }

            Section {
                TextField(
                    NSLocalizedString("profile.edit.name", comment: "Display name field"),
                    text: $model.draft.name
                )
                .textInputAutocapitalization(.words)
                .disabled(isBusy)

                TextField(
                    NSLocalizedString("profile.edit.bio", comment: "Bio field"),
                    text: $model.draft.bio,
                    axis: .vertical
                )
                .lineLimit(4 ... 10)
                .disabled(isBusy)
            } header: {
                Text(NSLocalizedString("profile.edit.details", comment: "Profile details section header"))
            }

            Section {
                ForEach($model.draft.links) { $link in
                    VStack(alignment: .leading, spacing: 8) {
                        TextField(
                            NSLocalizedString("profile.edit.link.name", comment: "Profile link name field"),
                            text: $link.name
                        )
                        .textInputAutocapitalization(.words)
                        .disabled(isBusy)

                        TextField(
                            NSLocalizedString("profile.edit.link.url", comment: "Profile link URL field"),
                            text: $link.url
                        )
                        .textInputAutocapitalization(.never)
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .disabled(isBusy)

                        Button(role: .destructive) {
                            model.draft.links.removeAll { $0.id == link.id }
                        } label: {
                            Label(NSLocalizedString("profile.edit.link.remove", comment: "Remove profile link button"), systemImage: "minus.circle")
                        }
                        .disabled(isBusy)
                    }
                    .padding(.vertical, 4)
                }

                Button {
                    model.draft.links.append(EditableProfileLink())
                } label: {
                    Label(NSLocalizedString("profile.edit.link.add", comment: "Add profile link button"), systemImage: "plus.circle")
                }
                .disabled(isBusy)
            } header: {
                Text(NSLocalizedString("profile.edit.links", comment: "Profile links section header"))
            } footer: {
                if model.hasIncompleteLink {
                    Text(
                        NSLocalizedString("profile.edit.link.error.incomplete", comment: "Incomplete profile link error")
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var avatarPreview: some View {
        if let selectedAvatarImage {
            Image(uiImage: selectedAvatarImage)
                .resizable()
                .scaledToFill()
                .frame(width: 96, height: 96)
                .clipShape(Circle())
        } else {
            KFImage(URL(string: model.account.actor.avatarUrl))
                .placeholder {
                    Color.gray.opacity(0.2)
                }
                .resizable()
                .scaledToFill()
                .frame(width: 96, height: 96)
                .clipShape(Circle())
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { isPresented in
                if !isPresented {
                    model.errorMessage = nil
                }
            }
        )
    }

    private func requestClose() {
        switch ProfileEditCloseRoute.resolve(hasChanges: model.hasChanges, isBusy: isBusy) {
        case .dismiss:
            dismiss()
        case .confirmDiscard:
            showDiscardConfirmation = true
        case .blocked:
            break
        }
    }

    private func discardSelectedAvatar() {
        photoLoadCoordinator.invalidate()
        isLoadingPhoto = false
        selectedPhoto = nil
        selectedAvatarImage = nil
        model.draft.avatarData = nil
    }

    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item else {
            photoLoadCoordinator.invalidate()
            isLoadingPhoto = false
            return
        }

        isLoadingPhoto = true
        let itemID = item.itemIdentifier ?? UUID().uuidString
        let resolution = await photoLoadCoordinator.load(itemID: itemID) {
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      UIImage(data: data) != nil
                else {
                    throw MediumUploadError.invalidImage
                }
                return .loaded(data)
            } catch {
                return .failed(UserFacingErrorMapper.map(error, context: .editProfile).localizedDescription)
            }
        }

        photoLoadCoordinator.applyIfCurrent(resolution) { attempt in
            isLoadingPhoto = false
            switch attempt {
            case let .loaded(data):
                model.draft.avatarData = data
                selectedAvatarImage = UIImage(data: data)
            case let .failed(message):
                selectedPhoto = nil
                selectedAvatarImage = nil
                model.draft.avatarData = nil
                model.errorMessage = message
            }
        }
    }

    private func save() async {
        guard await model.save() else { return }
        isClosing = true
        await authManager.fetchViewer()
        onSaved()
        dismiss()
    }
}
