import Foundation
@testable import HackersPub
import Testing

/// Asserts on the credential attached to each outgoing GraphQL request, not only on checkpoint state.
@Suite(.serialized)
struct MediumUploadCredentialBindingTests {
    @Test
    func restartedStartRequestIsNeverSentWithAnotherAccountsCredential() async throws {
        let fixture = try CredentialBindingFixture(initialToken: "session-a")
        let data = try checkpointTestImageData()
        let keyA = try fixture.checkpointKey(data: data, scopeIdentifier: "session-a")
        let keyB = try fixture.checkpointKey(data: data, scopeIdentifier: "session-b")
        try await fixture.makeStore().saveCheckpoint(checkpoint(
            key: keyA,
            uploadID: "expired-upload",
            expiresAt: .distantPast,
            fixture: fixture
        ))
        // Read 1 captures the scope and read 2 is the restart's pre-start check; the account
        // switches after that check but before the interceptor reads the live token.
        fixture.liveSession.switchSession(afterScopeReads: 2, to: "session-b")

        await expectUploadError("sessionChanged") {
            _ = try await fixture.makeService().uploadImageData(data)
        }

        #expect(fixture.graphQL.requests().filter { $0.authorization == "Bearer session-b" }.isEmpty)
        #expect(fixture.graphQL.requests().isEmpty)
        #expect(await fixture.uploadController.snapshotRequestCount() == 0)
        #expect(try await fixture.makeStore().loadCheckpoint(for: keyA) == nil)
        #expect(try await fixture.makeStore().loadCheckpoint(for: keyB) == nil)
    }

    @Test
    func freshStartRequestIsNeverSentWithAnotherAccountsCredential() async throws {
        let fixture = try CredentialBindingFixture(initialToken: "session-a")
        let data = try checkpointTestImageData()
        let keyA = try fixture.checkpointKey(data: data, scopeIdentifier: "session-a")
        fixture.liveSession.switchSession(afterScopeReads: 1, to: "session-b")

        await expectUploadError("sessionChanged") {
            _ = try await fixture.makeService().uploadImageData(data)
        }

        #expect(fixture.graphQL.requests().isEmpty)
        #expect(await fixture.uploadController.snapshotRequestCount() == 0)
        #expect(try await fixture.makeStore().loadCheckpoint(for: keyA) == nil)
    }

    @Test
    func pendingFinishIsNeverSentWithAnotherAccountsCredentialAndStaysResumable() async throws {
        let fixture = try CredentialBindingFixture(initialToken: "session-a")
        let data = try checkpointTestImageData()
        let keyA = try fixture.checkpointKey(data: data, scopeIdentifier: "session-a")
        try await fixture.makeStore().saveCheckpoint(checkpoint(
            key: keyA,
            uploadID: "pending-upload",
            expiresAt: fixture.clock.now().addingTimeInterval(60 * 60),
            fixture: fixture
        ))
        fixture.liveSession.switchSession(afterScopeReads: 1, to: "session-b")

        await expectUploadError("sessionChanged") {
            _ = try await fixture.makeService().uploadImageData(data)
        }

        #expect(fixture.graphQL.requests().isEmpty)
        // The finish was never sent, so the original account can still resume it later.
        let retained = try await fixture.makeStore().loadCheckpoint(for: keyA)
        #expect(retained?.uploadID == "pending-upload")
        #expect(retained?.state == .finishPending)
    }

    @Test
    func signOutBeforeStartSendsNoUnauthenticatedStartRequest() async throws {
        let fixture = try CredentialBindingFixture(initialToken: "session-a")
        let data = try checkpointTestImageData()
        fixture.liveSession.switchSession(afterScopeReads: 1, to: nil)

        await expectUploadError("notAuthenticated") {
            _ = try await fixture.makeService().uploadImageData(data)
        }

        #expect(fixture.graphQL.requests().isEmpty)
        #expect(await fixture.uploadController.snapshotRequestCount() == 0)
    }

    @Test
    func uploadStartedByAnotherAccountIsNeverSentWithTheLiveCredential() async throws {
        // The account changed between the tap and the upload, so the upload only ever sees "session-b".
        let fixture = try CredentialBindingFixture(initialToken: "session-b")
        let data = try checkpointTestImageData()

        await #expect(throws: ServiceResponseError.self) {
            try await AuthRequestCredentialBinding.$current.withValue(
                AuthRequestCredentialBinding(sessionToken: "session-a")
            ) {
                try await fixture.makeService().uploadImageData(data)
            }
        }

        #expect(fixture.graphQL.requests().isEmpty)
        #expect(await fixture.uploadController.snapshotRequestCount() == 0)
    }

    @Test
    func unchangedSessionAttachesTheCapturedCredentialToEveryRequest() async throws {
        let fixture = try CredentialBindingFixture(initialToken: "session-a")
        let data = try checkpointTestImageData()
        let keyA = try fixture.checkpointKey(data: data, scopeIdentifier: "session-a")

        let medium = try await fixture.makeService().uploadImageData(data)

        #expect(medium.id == "medium-upload-1")
        #expect(fixture.graphQL.requests() == [
            .init(operation: "start", authorization: "Bearer session-a"),
            .init(operation: "finish", authorization: "Bearer session-a")
        ])
        #expect(await fixture.uploadController.snapshotRequestCount() == 1)
        #expect(try await fixture.makeStore().loadCheckpoint(for: keyA) == nil)
    }

    private func checkpoint(
        key: MediumUploadCheckpointKey,
        uploadID: String,
        expiresAt: Date,
        fixture: CredentialBindingFixture
    ) throws -> MediumUploadCheckpoint {
        try MediumUploadCheckpoint(
            key: key,
            uploadID: uploadID,
            uploadURL: #require(URL(string: "https://\(fixture.uploadHost)/\(uploadID)")),
            method: "PUT",
            headers: [],
            expiresAt: expiresAt,
            state: .finishPending
        )
    }

    private func expectUploadError(
        _ expected: String,
        sourceLocation: SourceLocation = #_sourceLocation,
        _ operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            Issue.record("Expected \(expected), but the upload succeeded", sourceLocation: sourceLocation)
        } catch let error as MediumUploadError {
            let matches = switch error {
            case .sessionChanged: expected == "sessionChanged"
            case .notAuthenticated: expected == "notAuthenticated"
            default: false
            }
            if !matches {
                Issue.record("Expected \(expected), received \(error)", sourceLocation: sourceLocation)
            }
        } catch {
            Issue.record("Expected \(expected), received \(error)", sourceLocation: sourceLocation)
        }
    }
}
