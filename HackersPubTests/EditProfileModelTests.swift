@_spi(Unsafe) import ApolloAPI
import Foundation
@testable import HackersPub
import Testing

@MainActor
struct EditProfileModelTests {
    private let server = ProfileServer()

    @Test func onlyWhatTheAuthorChangedIsSent() async throws {
        // The app still holds the old bio; it was changed on the web meanwhile.
        let model = EditProfileModel(account: makeViewer(bio: "Old bio"), services: server.services)
        server.account = makeViewer(bio: "Newer bio from the web")
        #expect(!model.canSave)

        await model.load()
        #expect(model.phase == .ready)
        #expect(model.draft.bio == "Newer bio from the web")
        #expect(!model.canSave)
        model.draft.name = " Alicia "

        #expect(await model.save())

        let mutation = try #require(server.mutations.first)
        #expect(server.mutations.count == 1)
        #expect(mutation.id == "account-1")
        #expect(mutation.name == .some("Alicia"))
        #expect(mutation.bio == .none)
        #expect(mutation.links == .none)
        #expect(mutation.avatarMediumId == .none)
    }

    @Test func linksAndANewPictureAreSentOnTheirOwn() async throws {
        let model = EditProfileModel(account: makeViewer(), services: server.services)
        await model.load()
        model.draft.links.append(EditableProfileLink())
        #expect(model.hasChanges)
        #expect(!model.canSave)
        model.draft.links[1].name = "Code"
        #expect(model.hasIncompleteLink)
        model.draft.links[1].url = "https://example.com/code"
        model.draft.avatarData = Data([1])

        #expect(await model.save())

        let mutation = try #require(server.mutations.first)
        #expect(mutation.name == .none)
        #expect(mutation.links.unwrapped?.map(\.name) == ["Home", "Code"])
        #expect(mutation.avatarMediumId == .some("avatar-1"))
    }

    @Test func aFailedSaveKeepsTheEditsAndTheUploadedPicture() async {
        let model = EditProfileModel(account: makeViewer(), services: server.services)
        await model.load()
        model.draft.avatarData = Data([1])
        server.updateError = ServiceResponseError.graphQL([])

        #expect(await !model.save())
        #expect(model.errorMessage != nil)
        #expect(model.draft.avatarData == Data([1]))

        server.updateError = nil
        #expect(await model.save())
        #expect(server.uploadCount == 1)
    }

    @Test func aProfileThatCannotBeLoadedCannotBeSaved() async {
        let model = EditProfileModel(account: makeViewer(), services: server.services)
        server.loadError = URLError(.notConnectedToInternet)
        await model.load()

        let cause = UserFacingError(category: .offline, context: .editProfile)
        #expect(model.phase == .failed(cause.localizedDescription))
        model.draft.name = "Alicia"
        #expect(!model.canSave)

        server.loadError = nil
        await model.load()
        #expect(model.phase == .ready)
    }

    @Test func nothingIsSavedAfterTheAccountChanged() async {
        let model = EditProfileModel(account: makeViewer(), services: server.services)
        await model.load()
        model.draft.name = "Alicia"
        server.currentAccountID = "account-2"

        #expect(await !model.save())
        #expect(server.mutations.isEmpty)
        #expect(model.errorMessage != nil)
    }
}

@MainActor
private final class ProfileServer {
    var account = makeViewer()
    var currentAccountID = "account-1"
    var loadError: (any Error)?
    var updateError: (any Error)?
    private(set) var uploadCount = 0
    private(set) var mutations: [HackersPub.UpdateAccountMutation] = []

    var services: EditProfileServices {
        EditProfileServices(
            loadAccount: {
                if let error = self.loadError { throw error }
                return self.account
            },
            currentAccountID: { self.currentAccountID },
            sessionBinding: { AuthRequestCredentialBinding(sessionToken: "session-1") },
            uploadAvatar: { _ in
                self.uploadCount += 1
                return "avatar-\(self.uploadCount)"
            },
            update: { mutation in
                if let error = self.updateError { throw error }
                self.mutations.append(mutation)
            }
        )
    }
}

private func makeViewer(name: String = "Alice", bio: String = "Hello") -> HackersPub.ViewerQuery.Data.Viewer {
    let link = DataDict(
        data: ["id": "link-1", "name": "Home", "url": "https://example.com"],
        fulfilledFragments: []
    )
    return HackersPub.ViewerQuery.Data.Viewer(
        _dataDict: DataDict(
            data: ["id": "account-1", "name": name, "bio": bio, "links": [link]],
            fulfilledFragments: []
        )
    )
}
