import Apollo
import ApolloAPI
import Foundation
import Observation
import UIKit

struct EditableProfileLink: Identifiable, Equatable {
    let id: UUID
    var name: String
    var url: String

    init(id: UUID = UUID(), name: String = "", url: String = "") {
        self.id = id
        self.name = name
        self.url = url
    }
}

struct ProfileEditSnapshot: Equatable {
    var name: String
    var bio: String
    var links: [EditableProfileLink]
    /// A newly picked picture. The server offers no way to remove one.
    var avatarData: Data?
}

/// The profile fields that differ from the server's. Everything else stays out of the request, so
/// that a save cannot undo an edit made on another device.
struct ProfileUpdate: Equatable {
    struct Link: Equatable {
        let name: String
        let url: String
    }

    let name: String?
    let bio: String?
    let links: [Link]?

    var isEmpty: Bool {
        name == nil && bio == nil && links == nil
    }

    init(from baseline: ProfileEditSnapshot, to edited: ProfileEditSnapshot) {
        name = Self.changed(from: baseline.name, to: edited.name)
        bio = Self.changed(from: baseline.bio, to: edited.bio)
        let links = Self.normalized(edited.links)
        self.links = links == Self.normalized(baseline.links) ? nil : links
    }

    func mutation(accountID: String, avatarMediumID: String?) -> HackersPub.UpdateAccountMutation {
        HackersPub.UpdateAccountMutation(
            id: accountID,
            name: name.map { .some($0) } ?? .none,
            bio: bio.map { .some($0) } ?? .none,
            avatarMediumId: avatarMediumID.map { .some($0) } ?? .none,
            links: links.map { links in
                .some(links.map { HackersPub.AccountLinkInput(name: $0.name, url: $0.url) })
            } ?? .none
        )
    }

    private static func changed(from old: String, to new: String) -> String? {
        let new = new.trimmingCharacters(in: .whitespacesAndNewlines)
        return new == old.trimmingCharacters(in: .whitespacesAndNewlines) ? nil : new
    }

    private static func normalized(_ links: [EditableProfileLink]) -> [Link] {
        links
            .map {
                Link(
                    name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines),
                    url: $0.url.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            }
            .filter { !$0.name.isEmpty || !$0.url.isEmpty }
    }
}

/// The server calls of the profile editor.
@MainActor
struct EditProfileServices {
    typealias Account = HackersPub.ViewerQuery.Data.Viewer

    /// The signed-in account as the server has it now.
    var loadAccount: @MainActor () async throws -> Account
    var currentAccountID: @MainActor () -> String?
    var sessionBinding: @MainActor () -> AuthRequestCredentialBinding
    var uploadAvatar: @MainActor (Data) async throws -> String
    var update: @MainActor (HackersPub.UpdateAccountMutation) async throws -> Void

    static let live = EditProfileServices(
        loadAccount: {
            var configuration = apolloClient.defaultRequestConfiguration
            // The account details stay out of the cache on disk.
            configuration.writeResultsToCache = false
            let response = try await apolloClient.fetch(
                query: HackersPub.ViewerQuery(),
                cachePolicy: .networkOnly,
                requestConfiguration: configuration
            )
            if let viewer = response.data?.viewer { return viewer }
            if let errors = response.errors, !errors.isEmpty {
                throw ServiceResponseError.graphQL(errors)
            }
            throw ServiceResponseError.notAuthenticated
        },
        currentAccountID: { AuthManager.shared.accountIdentity?.id },
        sessionBinding: { .currentSession() },
        uploadAvatar: { data in
            try await MediumUploadService.shared.uploadImageData(data).id
        },
        update: { mutation in
            _ = try await apolloClient.payload(of: mutation)
        }
    )
}

/// One profile editor: loads the current profile, then saves only what the author changed.
@MainActor
@Observable
final class EditProfileModel {
    typealias Account = EditProfileServices.Account

    enum Phase: Equatable {
        case loading
        case failed(String)
        case ready
    }

    private(set) var account: Account
    private(set) var phase = Phase.loading
    private(set) var isSaving = false
    private(set) var baseline: ProfileEditSnapshot
    var draft: ProfileEditSnapshot {
        didSet {
            if draft.avatarData != oldValue.avatarData { uploadedAvatarMediumID = nil }
        }
    }

    var errorMessage: String?

    @ObservationIgnored private var uploadedAvatarMediumID: String?
    @ObservationIgnored private let services: EditProfileServices
    @ObservationIgnored private let saveCoordinator = ProfileSaveCoordinator()

    init(account: Account, services: EditProfileServices = .live) {
        self.account = account
        self.services = services
        let snapshot = ProfileEditSnapshot(account)
        baseline = snapshot
        draft = snapshot
    }

    var hasChanges: Bool {
        draft != baseline
    }

    var canSave: Bool {
        phase == .ready && !isSaving
            && !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !hasIncompleteLink
            && (draft.avatarData != nil || !update.isEmpty)
    }

    private var update: ProfileUpdate {
        ProfileUpdate(from: baseline, to: draft)
    }

    /// The app may have loaded the account long ago, and the profile can be edited on the web too.
    func load() async {
        guard phase != .ready else { return }
        phase = .loading
        do {
            let loaded = try await AuthRequestCredentialBinding.$current.withValue(sessionBinding()) {
                try await services.loadAccount()
            }
            guard loaded.id == account.id else { throw ServiceResponseError.notAuthenticated }
            account = loaded
            baseline = ProfileEditSnapshot(loaded)
            draft = baseline
            phase = .ready
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(UserFacingErrorMapper.map(error, context: .editProfile).localizedDescription)
        }
    }

    /// Returns whether the profile was saved and the editor can close.
    func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        defer { isSaving = false }

        let submitted = draft
        let update = self.update
        let result: RevisionedOperationResult<ProfileSaveMutationResponse>
        do {
            result = try await AuthRequestCredentialBinding.$current.withValue(sessionBinding()) {
                await saveCoordinator.save(
                    snapshot: submitted,
                    currentSnapshot: { self.draft },
                    operation: { await self.perform(update, avatarData: submitted.avatarData) }
                )
            }
        } catch {
            errorMessage = UserFacingErrorMapper.map(error, context: .editProfile).localizedDescription
            return false
        }

        switch result {
        case .blocked:
            return false
        case .stale:
            errorMessage = NSLocalizedString(
                "profile.edit.error.changedDuringSave",
                comment: "Profile changed during save error"
            )
            return false
        case let .current(.failed(message)):
            errorMessage = message
            return false
        case .current(.saved):
            return true
        }
    }

    var hasIncompleteLink: Bool {
        draft.links.contains { link in
            link.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                != link.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private func perform(_ update: ProfileUpdate, avatarData: Data?) async -> ProfileSaveMutationResponse {
        do {
            var avatarMediumID: String?
            if let avatarData {
                avatarMediumID = try await ProfileAvatarMediumCache.resolveMediumID(
                    for: avatarData,
                    selectedAvatarData: { self.draft.avatarData },
                    cachedMediumID: { self.uploadedAvatarMediumID },
                    cacheMediumID: { self.uploadedAvatarMediumID = $0 },
                    upload: services.uploadAvatar
                )
            }
            try await services.update(update.mutation(accountID: account.id, avatarMediumID: avatarMediumID))
            return .saved
        } catch {
            return .failed(UserFacingErrorMapper.map(error, context: .editProfile).localizedDescription)
        }
    }

    /// The live session, as long as it still belongs to the account being edited.
    private func sessionBinding() throws -> AuthRequestCredentialBinding {
        guard services.currentAccountID() == account.id else {
            throw ServiceResponseError.notAuthenticated
        }
        return services.sessionBinding()
    }
}

private extension ProfileEditSnapshot {
    init(_ account: EditProfileModel.Account) {
        self.init(
            name: account.name,
            bio: account.bio,
            links: account.links.map { EditableProfileLink(name: $0.name, url: $0.url) }
        )
    }
}
