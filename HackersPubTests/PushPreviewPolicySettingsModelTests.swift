import Foundation
@testable import HackersPub
import Testing

@MainActor
struct PushPreviewPolicySettingsModelTests {
    @Test func loadsThenSavesTheConfirmedPolicy() async {
        var saved: [(String, HackersPub.PushNotificationPreviewPolicy)] = []
        let model = PushPreviewPolicySettingsModel(
            load: { PushPreviewPolicySnapshot(accountID: "acct", policy: .publicOnly) },
            save: { id, policy in
                saved.append((id, policy))
                return policy
            }
        )

        await model.reload()
        #expect(model.policy == .publicOnly)

        await model.select(.all)

        #expect(model.policy == .all)
        #expect(saved.count == 1)
        #expect(saved.first?.0 == "acct")
        #expect(saved.first?.1 == .all)
        #expect(model.errorMessage == nil)
        #expect(!model.isSaving)
    }

    @Test func aFailedSaveRevertsAndReportsAnError() async {
        let model = PushPreviewPolicySettingsModel(
            load: { PushPreviewPolicySnapshot(accountID: "acct", policy: .none) },
            save: { _, _ in throw URLError(.timedOut) }
        )
        await model.reload()

        await model.select(.all)

        #expect(model.policy == HackersPub.PushNotificationPreviewPolicy.none)
        #expect(model.errorMessage != nil)
        #expect(!model.isSaving)
    }

    @Test func aFailedLoadDisablesSelection() async {
        var saveCount = 0
        let model = PushPreviewPolicySettingsModel(
            load: { throw URLError(.notConnectedToInternet) },
            save: { _, policy in
                saveCount += 1
                return policy
            }
        )
        await model.reload()

        await model.select(.all)

        #expect(model.policy == nil)
        #expect(model.displayState == .unavailable)
        #expect(model.errorMessage != nil)
        #expect(saveCount == 0)
    }

    @Test func displayStateIsLoadingBeforeFirstLoadAndLoadedAfterwards() async {
        let model = PushPreviewPolicySettingsModel(
            load: { PushPreviewPolicySnapshot(accountID: "acct", policy: .all) },
            save: { _, policy in policy }
        )

        #expect(model.displayState == .loading)

        await model.reload()

        #expect(model.displayState == .loaded(.all))
    }

    @Test func reloadDuringAnInFlightSavePreservesTheConfirmedSelection() async {
        var loadCount = 0
        var releaseSave: CheckedContinuation<HackersPub.PushNotificationPreviewPolicy, any Error>?
        let model = PushPreviewPolicySettingsModel(
            load: {
                loadCount += 1
                return PushPreviewPolicySnapshot(accountID: "acct", policy: .none)
            },
            save: { _, _ in
                try await withCheckedThrowingContinuation { continuation in
                    releaseSave = continuation
                }
            }
        )

        await model.reload()
        #expect(model.policy == HackersPub.PushNotificationPreviewPolicy.none)
        #expect(loadCount == 1)

        let saveTask = Task { @MainActor in await model.select(.all) }
        while releaseSave == nil { await Task.yield() }
        #expect(model.policy == .all)
        #expect(model.isSaving)

        // Returning to the section re-runs reload() while the save is still in flight.
        await model.reload()
        #expect(loadCount == 1)
        #expect(model.policy == .all)
        #expect(model.isSaving)

        releaseSave?.resume(returning: .all)
        await saveTask.value

        #expect(model.policy == .all)
        #expect(model.displayState == .loaded(.all))
        #expect(!model.isSaving)
        #expect(model.errorMessage == nil)
    }

    @Test func reloadDuringAFailingSaveStillRevertsToThePreviousPolicy() async {
        var releaseSave: CheckedContinuation<HackersPub.PushNotificationPreviewPolicy, any Error>?
        let model = PushPreviewPolicySettingsModel(
            load: { PushPreviewPolicySnapshot(accountID: "acct", policy: .none) },
            save: { _, _ in
                try await withCheckedThrowingContinuation { continuation in
                    releaseSave = continuation
                }
            }
        )

        await model.reload()
        let saveTask = Task { @MainActor in await model.select(.all) }
        while releaseSave == nil { await Task.yield() }

        await model.reload()
        #expect(model.isSaving)

        releaseSave?.resume(throwing: URLError(.timedOut))
        await saveTask.value

        #expect(model.policy == HackersPub.PushNotificationPreviewPolicy.none)
        #expect(!model.isSaving)
        #expect(model.errorMessage != nil)
    }
}
