import ApolloAPI
import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit

@MainActor
struct ComposeModelTests {
    private let stub = ComposeServicesStub()

    // MARK: - Publishing

    @Test func aNewNoteIsSentAndRefreshesTimelines() async throws {
        let model = ComposeModel(quotedPostId: "quoted", services: stub.services)
        await model.start()
        model.content = "Hello"
        model.visibility = .case(.unlisted)
        model.language = "ko"

        let didPublish = try await #require(model.publish()).value

        #expect(didPublish)
        let mutation = try #require(stub.mutations.first)
        #expect(stub.mutations.count == 1)
        #expect(mutation.content == "Hello")
        #expect(mutation.visibility == .case(.unlisted))
        #expect(mutation.language == "ko")
        #expect(mutation.quotedPostId == .some("quoted"))
        #expect(mutation.replyTargetId == .none)
        #expect(stub.timelineRefreshCount == 1)
        #expect(stub.events.isEmpty)
        #expect(!model.isBusy)
    }

    @Test func aReplyAnnouncesItselfInsteadOfRefreshingTimelines() async throws {
        let model = ComposeModel(replyToPostId: "parent", services: stub.services)
        #expect(!model.canPost)
        #expect(model.publish() == nil)
        await model.start()
        model.content += "Thanks"

        let didPublish = try await #require(model.publish()).value

        #expect(didPublish)
        let mutation = try #require(stub.mutations.first)
        #expect(mutation.content == "@alice@example.com Thanks")
        #expect(mutation.visibility == .case(.followers))
        #expect(mutation.replyTargetId == .some("parent"))
        #expect(stub.events == [.replyCreated(parentPostID: "parent", replyPostID: "note-1")])
        #expect(stub.timelineRefreshCount == 0)
    }

    @Test(arguments: [
        CreateNoteDispatchOutcome.failed,
        .notAuthenticated,
        .invalidInput(path: "input.content")
    ])
    func aRefusedNoteStaysOpenWithAMessage(outcome: CreateNoteDispatchOutcome) async throws {
        stub.createNote = { outcome }
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"
        model.language = "ko"

        let didPublish = try await #require(model.publish()).value

        #expect(!didPublish)
        #expect(model.isErrorPresented)
        #expect(model.content == "Hello")
        #expect(stub.timelineRefreshCount == 0)
        #expect(stub.rememberedLanguage == nil)
        #expect(!model.isBusy)
    }

    @Test func aFailedRequestStaysOpenAndCanBeSentAgain() async throws {
        stub.createNote = { throw ServiceResponseError.notAllowed }
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"
        #expect(try await #require(model.publish()).value == false)
        #expect(model.isErrorPresented)

        stub.createNote = { .created(id: "note-2") }
        #expect(try await #require(model.publish()).value)
    }

    @Test func aSecondTapWhileSendingDoesNothing() async throws {
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"

        let publication = try #require(model.publish())
        #expect(model.isSubmitting)
        #expect(model.publish() == nil)
        #expect(!model.requestDismiss())

        #expect(await publication.value)
        #expect(stub.mutations.count == 1)
    }

    @Test func photosAreUploadedOnceWithoutMetadata() async throws {
        stub.createNote = { .failed }
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Two photos"
        await model.addPhotos([
            { ImagePayloadPolicyFixtures.jpeg },
            { ImagePayloadPolicyFixtures.png }
        ])?.value
        try #require(model.photoAttachments.count == 2)
        model.photoAttachments[0].alt = "First"
        model.photoAttachments[1].alt = " Second "

        #expect(try await #require(model.publish()).value == false)
        stub.createNote = { .created(id: "note-1") }
        #expect(try await #require(model.publish()).value)

        #expect(stub.uploads.count == 2)
        #expect(stub.uploads.allSatisfy { $0.range(of: Data("SENTINEL".utf8)) == nil })
        #expect(stub.altTextContexts.isEmpty)
        let media = try #require(stub.mutations.last?.media.unwrapped)
        #expect(media.map(\.alt) == ["First", "Second"])
        #expect(media.map(\.mediumId) == ["medium-1", "medium-2"])
    }

    @Test func refusedMediaAreUploadedAgainOnTheNextAttempt() async throws {
        stub.createNote = { .invalidInput(path: "input.media.0.mediumId") }
        let model = try await modelWithPhoto(alt: "A square")
        #expect(try await #require(model.publish()).value == false)

        stub.createNote = { .created(id: "note-1") }
        #expect(try await #require(model.publish()).value)

        #expect(stub.uploads.count == 2)
        #expect(stub.mutations.last?.media.unwrapped?.map(\.mediumId) == ["medium-2"])
    }

    @Test func unreadableAndSurplusPhotosAreReported() async {
        let model = ComposeModel(services: stub.services)
        let good: ComposePhotoLoader = { ImagePayloadPolicyFixtures.png }
        let bad: ComposePhotoLoader = { throw ComposeServicesStub.Failure.expected }

        let loading = model.addPhotos([bad] + Array(repeating: good, count: 10))
        #expect(model.isLoadingPhotos)
        #expect(model.addPhotos([good]) == nil)
        await loading?.value

        #expect(model.photoAttachments.count == 9)
        #expect(model.isErrorPresented)
        #expect(!model.isBusy)
    }

    @Test func aTooLargePhotoIsReportedWhenItIsAdded() async {
        let model = ComposeModel(services: stub.services)
        var feedback = ComposePhotoLoadFeedback(omittedForLimitCount: 0)
        feedback.recordFailure(MediumUploadError.fileTooLarge)
        #expect(feedback.failedCount == 0)
        #expect(feedback.localizedMessage() != nil)

        await model.addPhotos([{ Data("not an image".utf8) }])?.value
        #expect(model.photoAttachments.isEmpty)
        #expect(model.isErrorPresented)
    }

    private func modelWithPhoto(alt: String = "") async throws -> ComposeModel {
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Look at this"
        await model.addPhotos([{ ImagePayloadPolicyFixtures.png }])?.value
        try #require(model.photoAttachments.count == 1)
        model.photoAttachments[0].alt = alt
        return model
    }

    // MARK: - Cancelling

    @Test(arguments: [true, false])
    func cancellingAnUploadKeepsEverythingAndPostsNothing(serverStillAnswers: Bool) async throws {
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Two photos"
        await model.addPhotos([
            { ImagePayloadPolicyFixtures.jpeg },
            { ImagePayloadPolicyFixtures.png }
        ])?.value
        try #require(model.photoAttachments.count == 2)
        model.photoAttachments[0].alt = "First"
        model.photoAttachments[1].alt = "Second"
        let (secondUploads, secondUploadStarted) = AsyncStream.makeStream(of: Void.self)
        stub.beforeUploadAnswers = { [stub] in
            guard stub.uploads.count == 2 else { return }
            secondUploadStarted.yield()
            do {
                try await Task.sleep(for: .seconds(3600))
            } catch where serverStillAnswers {
                // The answer was already on its way when the author cancelled.
            }
        }

        let publication = try #require(model.publish())
        for await _ in secondUploads { break }
        #expect(model.submissionProgress == .uploading(photo: 2, count: 2))
        model.cancelUpload()

        #expect(await publication.value == false)
        #expect(stub.mutations.isEmpty)
        #expect(model.content == "Two photos")
        #expect(model.photoAttachments.map(\.alt) == ["First", "Second"])
        #expect(!model.isErrorPresented)
        #expect(!model.isDeliveryUnconfirmed)
        #expect(!model.isBusy)
        #expect(!model.isCancellingUpload)
        #expect(model.submissionProgress == nil)

        // The next attempt only sends what is missing.
        stub.beforeUploadAnswers = {}
        #expect(try await #require(model.publish()).value)
        #expect(stub.mutations.count == 1)
        #expect(stub.uploads.count == (serverStillAnswers ? 2 : 3))
    }

    @Test func theNoteItselfCannotBeCancelled() async throws {
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"
        stub.createNote = {
            #expect(model.submissionProgress == .sending)
            model.cancelUpload()
            #expect(!model.isCancellingUpload)
            try Task.checkCancellation()
            return .created(id: "note-1")
        }

        #expect(try await #require(model.publish()).value)
    }

    @Test func aFailedUploadSaysWhichPhotoAndWhy() async throws {
        stub.beforeUploadAnswers = { throw URLError(.notConnectedToInternet) }
        let model = try await modelWithPhoto(alt: "A square")

        #expect(try await #require(model.publish()).value == false)

        let failure = ComposePhotoUploadFailure(photoNumber: 1, cause: URLError(.notConnectedToInternet))
        #expect(model.presentation.errorMessage == failure.message)
        #expect(stub.mutations.isEmpty)
    }

    // MARK: - Visibility and quote policy

    @Test func theAccountsDefaultsAreShownAndSent() async throws {
        stub.account = account(visibility: .case(.unlisted), quotePolicy: .case(.followers))
        let model = ComposeModel(services: stub.services)
        await model.start()
        #expect(model.visibility == .case(.unlisted))
        #expect(model.quotePolicy == .case(.followers))
        model.content = "Hello"

        #expect(try await #require(model.publish()).value)

        #expect(stub.mutations.first?.visibility == .case(.unlisted))
        #expect(stub.mutations.first?.quotePolicy == .some(.case(.followers)))
    }

    @Test func aRestrictedNoteSendsTheOnlyPolicyTheServerAllows() async throws {
        stub.account = account(visibility: .case(.followers), quotePolicy: .case(.everyone))
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"

        #expect(try await #require(model.publish()).value)

        #expect(stub.mutations.first?.visibility == .case(.followers))
        #expect(stub.mutations.first?.quotePolicy == .some(.case(.`self`)))
    }

    @Test func unknownDefaultsAskForAChoiceInsteadOfPostingPublicly() async throws {
        stub.account = nil
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"

        #expect(model.visibility == nil)
        #expect(model.publishBlocker == .visibility)
        #expect(model.publishBlocker?.message != nil)
        #expect(model.publish() == nil)

        model.visibility = .case(.public)
        #expect(model.publishBlocker == .quotePolicy)
        #expect(model.publish() == nil)

        model.quotePolicy = .case(.everyone)
        #expect(try await #require(model.publish()).value)
        #expect(stub.mutations.count == 1)
    }

    @Test func defaultsThatArriveLateDoNotReplaceAChoice() async {
        stub.account = nil
        stub.loadedAccount = account(visibility: .case(.unlisted), quotePolicy: .case(.followers))
        let model = ComposeModel(services: stub.services)
        model.visibility = .case(.followers)

        await model.start()

        #expect(model.visibility == .case(.followers))
        #expect(model.quotePolicy == .case(.followers))
    }

    private func account(
        visibility: GraphQLEnum<HackersPub.PostVisibility>,
        quotePolicy: GraphQLEnum<HackersPub.QuotePolicy>
    ) -> ComposeAccount {
        ComposeAccount(
            id: "account-1",
            handle: "@me@example.com",
            defaultVisibility: visibility,
            defaultQuotePolicy: quotePolicy
        )
    }

    // MARK: - Alt text

    @Test func aPhotoWithoutAltTextBlocksPublishing() async throws {
        let model = try await modelWithPhoto(alt: "  ")

        #expect(model.publishBlocker == .missingAltText)
        #expect(model.publishBlocker?.message != nil)
        #expect(model.publish() == nil)
        #expect(stub.uploads.isEmpty)
    }

    @Test func generatedAltTextHasToBeReviewed() async throws {
        let model = try await modelWithPhoto()
        let id = model.photoAttachments[0].id

        try await model.generateAltText(for: id)
        #expect(model.photoAttachments[0].alt == "Generated description")
        #expect(model.publishBlocker == .unreviewedAltText)
        #expect(model.publish() == nil)

        model.photoAttachments[0].confirmAlt()
        #expect(model.canPost)

        try await model.generateAltText(for: id)
        model.photoAttachments[0].alt += ", edited"
        #expect(model.canPost)
    }

    @Test func aFailedGenerationLeavesTypingAndPublishingAvailable() async throws {
        stub.generateAltText = { throw ComposeServicesStub.Failure.expected }
        let model = try await modelWithPhoto()

        await #expect(throws: ComposeServicesStub.Failure.self) {
            try await model.generateAltText(for: model.photoAttachments[0].id)
        }
        model.photoAttachments[0].alt = "Typed by hand"

        #expect(try await #require(model.publish()).value)
        #expect(stub.uploads.count == 1)
        #expect(stub.mutations.first?.media.unwrapped?.map(\.alt) == ["Typed by hand"])
    }

    // MARK: - Lost response

    @Test func aLostResponseKeepsTheTextAndNeverRepeatsByItself() async throws {
        stub.createNote = { throw URLError(.networkConnectionLost) }
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"

        #expect(try await #require(model.publish()).value == false)
        #expect(model.isDeliveryUnconfirmed)
        #expect(model.presentation.showsUnconfirmedDelivery)
        #expect(!model.isErrorPresented)
        #expect(model.content == "Hello")
        #expect(stub.mutations.count == 1)

        // Tapping Post again asks first.
        model.presentation.showsUnconfirmedDelivery = false
        #expect(model.publish() == nil)
        #expect(model.presentation.showsUnconfirmedDelivery)
        #expect(stub.mutations.count == 1)

        stub.createNote = { .created(id: "note-1") }
        #expect(try await #require(model.publish(confirmingRepeat: true)).value)
        #expect(stub.mutations.count == 2)
    }

    @Test func aRequestThatNeverLeftIsAnOrdinaryError() async throws {
        stub.createNote = { throw URLError(.notConnectedToInternet) }
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"

        #expect(try await #require(model.publish()).value == false)

        #expect(!model.isDeliveryUnconfirmed)
        #expect(model.isErrorPresented)
    }

    // MARK: - Account changes

    @Test func aNoteIsNotSentFromAnotherAccount() async throws {
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"
        stub.account = ComposeAccount(
            id: "account-2",
            handle: "@other@example.com",
            defaultVisibility: .case(.public),
            defaultQuotePolicy: .case(.everyone)
        )

        #expect(model.publish() == nil)

        #expect(stub.mutations.isEmpty)
        #expect(model.isErrorPresented)
        #expect(!model.isBusy)
    }

    @Test func requestsAreBoundToTheSessionOfTheTap() async throws {
        var bindings: [AuthRequestCredentialBinding?] = []
        stub.createNote = {
            bindings.append(AuthRequestCredentialBinding.current)
            return .created(id: "note-1")
        }
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"

        let publication = try #require(model.publish())
        stub.sessionToken = "session-2"
        _ = await publication.value

        let binding = try #require(bindings.first ?? nil)
        #expect(throws: Never.self) { try binding.validate("session-1") }
        #expect(throws: ServiceResponseError.self) { try binding.validate("session-2") }
    }

    // MARK: - Recovery

    @Test func anInterruptedNoteComesBackWithItsPhotosAndChoices() async throws {
        stub.createNote = { throw URLError(.timedOut) }
        let interrupted = try await modelWithPhoto(alt: "A square")
        await interrupted.start()
        interrupted.visibility = .case(.unlisted)
        interrupted.language = "ko"
        #expect(try await #require(interrupted.publish()).value == false)
        interrupted.saveRecoveryDraft()
        await interrupted.waitForRecoverySaves()
        stub.relaunch()

        let model = ComposeModel(services: stub.services)
        #expect(!model.isEditable)
        await model.start()
        #expect(model.isRecoveryOffered)
        #expect(model.content.isEmpty)
        await model.restoreRecoveredDraft()?.value

        #expect(model.content == "Look at this")
        #expect(model.isContentDirty)
        #expect(model.isEditable)
        #expect(model.visibility == .case(.unlisted))
        #expect(model.language == "ko")
        #expect(model.isDeliveryUnconfirmed)
        #expect(model.photoAttachments.map(\.alt) == ["A square"])

        // The finished upload is reused, and publishing deletes the file.
        stub.createNote = { .created(id: "note-1") }
        #expect(try await #require(model.publish(confirmingRepeat: true)).value)
        #expect(stub.uploads.count == 1)
        await model.waitForRecoverySaves()
        #expect(await !isRecoveryOffered())
    }

    @Test func aRestoredReplyKeepsOneMention() async {
        let interrupted = ComposeModel(replyToPostId: "parent", services: stub.services)
        await interrupted.start()
        interrupted.content += "Thanks"
        interrupted.saveRecoveryDraft()
        await interrupted.waitForRecoverySaves()
        stub.relaunch()

        let model = ComposeModel(replyToPostId: "parent", services: stub.services)
        await model.start()
        await model.restoreRecoveredDraft()?.value

        #expect(model.content == "@alice@example.com Thanks")
        #expect(await !isRecoveryOffered())
    }

    @Test func discardingDeletesTheFileEvenAfterAPendingSave() async {
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Secret"
        model.saveRecoveryDraft()
        model.discard()
        model.recoveryContentDidChange()
        model.saveRecoveryDraft()
        await model.waitForRecoverySaves()

        #expect(await !isRecoveryOffered())
    }

    @Test func nothingIsSavedAfterTheAccountSignedOut() async {
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Secret"
        stub.recoveryAccountID = nil
        model.saveRecoveryDraft()
        await model.waitForRecoverySaves()
        stub.recoveryAccountID = "account-1"

        #expect(await !isRecoveryOffered())
    }

    @Test func anUnansweredOfferIsNotOverwritten() async {
        let first = ComposeModel(services: stub.services)
        await first.start()
        first.content = "Old text"
        first.saveRecoveryDraft()
        await first.waitForRecoverySaves()
        stub.relaunch()

        let second = ComposeModel(services: stub.services)
        await second.start()
        second.saveRecoveryDraft()
        await second.waitForRecoverySaves()

        #expect(await isRecoveryOffered())
    }

    /// Whether a composer offers something after the app was started again.
    private func isRecoveryOffered() async -> Bool {
        stub.relaunch()
        let model = ComposeModel(services: stub.services)
        await model.start()
        return model.isRecoveryOffered
    }

    @Test func twoOpenNotesDoNotShareTheirText() async {
        let first = ComposeModel(services: stub.services)
        await first.start()
        first.content = "First window"
        first.saveRecoveryDraft()
        await first.waitForRecoverySaves()

        let second = ComposeModel(services: stub.services)
        await second.start()
        #expect(!second.isRecoveryOffered)
        second.content = "Second window"
        second.saveRecoveryDraft()
        second.discard()
        await second.waitForRecoverySaves()

        #expect(await isRecoveryOffered())
    }

    @Test func aCrashWhileSendingIsRememberedAsPossiblyPosted() async throws {
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"
        var offered: Bool?
        var restored: ComposeModel?
        stub.createNote = { [stub] in
            // The app ends here: whatever is on the device now is all that a restart finds.
            stub.relaunch()
            let next = ComposeModel(services: stub.services)
            await next.start()
            offered = next.isRecoveryOffered
            await next.restoreRecoveredDraft()?.value
            restored = next
            return .created(id: "note-1")
        }

        _ = await model.publish()?.value

        #expect(offered == true)
        let next = try #require(restored)
        #expect(next.content == "Hello")
        #expect(next.isDeliveryUnconfirmed)
        #expect(next.publish() == nil)
        #expect(next.presentation.showsUnconfirmedDelivery)
        #expect(stub.mutations.count == 1)
    }

    /// A note about a news story starts with text and can be posted as it is.
    @Test func anUnchangedPreparedNoteIsRememberedAsPossiblyPosted() async throws {
        stub.createNote = { throw URLError(.timedOut) }
        let model = ComposeModel(initialContent: "A story https://example.com", services: stub.services)
        await model.start()
        _ = await model.publish()?.value
        await model.waitForRecoverySaves()

        stub.relaunch()
        let next = ComposeModel(initialContent: "A story https://example.com", services: stub.services)
        await next.start()
        #expect(next.isRecoveryOffered)
        #expect(next.publish() == nil)
        // Until the restored note is complete, the text from before is still there.
        let restoration = next.restoreRecoveredDraft()
        #expect(!next.canPost)
        #expect(next.publish() == nil)
        #expect(!next.presentation.showsUnconfirmedDelivery)
        await restoration?.value

        #expect(next.content == "A story https://example.com")
        #expect(next.publish() == nil)
        #expect(next.presentation.showsUnconfirmedDelivery)
        #expect(stub.mutations.count == 1)
    }

    @Test(arguments: [true, false])
    func aNoteThatWasCertainlyNotPostedIsNotMarked(isRefused: Bool) async throws {
        stub.createNote = {
            guard isRefused else { throw URLError(.notConnectedToInternet) }
            return .invalidInput(path: "input.content")
        }
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"
        #expect(try await #require(model.publish()).value == false)
        #expect(!model.isDeliveryUnconfirmed)
        await model.waitForRecoverySaves()

        stub.relaunch()
        let next = ComposeModel(services: stub.services)
        await next.start()
        await next.restoreRecoveredDraft()?.value
        #expect(next.content == "Hello")
        #expect(!next.isDeliveryUnconfirmed)
    }

    @Test func aRefusedRepeatDoesNotSettleTheFirstAttempt() async throws {
        stub.createNote = { throw URLError(.timedOut) }
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Hello"
        _ = await model.publish()?.value
        stub.createNote = { throw URLError(.notConnectedToInternet) }
        _ = await model.publish(confirmingRepeat: true)?.value

        #expect(model.isDeliveryUnconfirmed)
    }

    @Test func textIsKeptWhenTheAppStartsOffline() async {
        stub.account = nil
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Written on the train"
        model.saveRecoveryDraft()
        await model.waitForRecoverySaves()

        #expect(await isRecoveryOffered())
    }

    @Test func textIsKeptOnceTheAccountIsKnown() async {
        stub.account = nil
        stub.recoveryAccountID = nil
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "Written before signing in finished"
        stub.recoveryAccountID = "account-1"
        await model.recoveryAccountDidChange()
        await model.waitForRecoverySaves()

        #expect(await isRecoveryOffered())
    }

    // MARK: - Reply mentions

    @Test func theCursorWaitsAfterTheReplyMention() async {
        let model = ComposeModel(replyToPostId: "parent", services: stub.services)

        await model.start()

        #expect(model.content == "@alice@example.com ")
        #expect(model.selectedTextRange == NSRange(location: 19, length: 0))
        #expect(!model.isContentDirty)
        #expect(model.requestDismiss())
    }

    @Test func theCursorWaitsAfterInitialMentions() {
        let model = ComposeModel(
            initialMentions: ["@alice@example.com"],
            initialContent: "Hi",
            services: stub.services
        )

        #expect(model.content == "@alice@example.com Hi")
        #expect(model.selectedTextRange == NSRange(location: 19, length: 0))
    }

    @Test func theTextViewShowsTheRequestedCursor() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let model = ComposeModel(replyToPostId: "parent", initialContent: "existing", services: stub.services)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: ComposeEditorPane(model: model))
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()

        await model.start()

        var textView: UITextView?
        for _ in 0 ..< 200 {
            window.layoutIfNeeded()
            textView = window.firstDescendant(of: UITextView.self)
            if textView?.text == "@alice@example.com existing" { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let editor = try #require(textView)
        #expect(editor.text == "@alice@example.com existing")
        #expect(editor.selectedRange == NSRange(location: 19, length: 0))
        #expect(model.selectedTextRange == NSRange(location: 19, length: 0))

        // Typing goes where the cursor is.
        editor.insertText("Thanks")
        #expect(model.content == "@alice@example.com Thanksexisting")
    }

    @Test func theTextViewTakesTheFocusOnceTypingIsPossible() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let model = ComposeModel(services: stub.services)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: ComposeEditorPane(model: model))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        let editor = try #require(window.firstDescendant(of: ComposeUITextView.self))
        #expect(!editor.isFirstResponder)
        #expect(editor.accessibilityLabel == NSLocalizedString("compose.placeholder", comment: ""))

        await model.start()

        for _ in 0 ..< 200 where !editor.isFirstResponder {
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(editor.isFirstResponder)
    }

    // MARK: - Language

    @Test func aDetectedLanguageIsSentButNotRemembered() async throws {
        stub.rememberedLanguage = "en"
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.content = "@hongminhee@hackers.pub 감사합니다"
        model.contentDidChange()
        #expect(model.language == "ko")

        #expect(try await #require(model.publish()).value)

        #expect(stub.mutations.first?.language == "ko")
        #expect(stub.rememberedLanguage == "en")
        #expect(ComposeModel(services: stub.services).language == "en")
    }

    @Test func aChosenLanguageBeatsDetectionAndIsRemembered() async throws {
        let model = ComposeModel(services: stub.services)
        await model.start()
        model.language = "ja"
        model.content = "감사합니다"
        model.contentDidChange()
        #expect(model.language == "ja")

        #expect(try await #require(model.publish()).value)

        #expect(stub.mutations.first?.language == "ja")
        #expect(ComposeModel(services: stub.services).language == "ja")
    }
}

private extension UIView {
    func firstDescendant<View: UIView>(of type: View.Type) -> View? {
        for subview in subviews {
            if let match = subview as? View ?? subview.firstDescendant(of: type) { return match }
        }
        return nil
    }
}
