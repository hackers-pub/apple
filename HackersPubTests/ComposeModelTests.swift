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
        await model.reloadReplyContext(currentViewerHandle: "@me@example.com")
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
        stub.createNote = { throw ComposeServicesStub.Failure.expected }
        let model = ComposeModel(services: stub.services)
        model.content = "Hello"
        #expect(try await #require(model.publish()).value == false)
        #expect(model.isErrorPresented)

        stub.createNote = { .created(id: "note-2") }
        #expect(try await #require(model.publish()).value)
    }

    @Test func aSecondTapWhileSendingDoesNothing() async throws {
        let model = ComposeModel(services: stub.services)
        model.content = "Hello"

        let publication = try #require(model.publish())
        #expect(model.isSubmitting)
        #expect(model.publish() == nil)
        #expect(!model.requestDismiss())

        #expect(await publication.value)
        #expect(stub.mutations.count == 1)
    }

    @Test func photosAreUploadedOnceAndMissingAltTextIsGenerated() async throws {
        stub.createNote = { throw ComposeServicesStub.Failure.expected }
        let model = ComposeModel(services: stub.services)
        model.content = "Two photos"
        await model.addPhotos([
            { ImagePayloadPolicyFixtures.jpeg },
            { ImagePayloadPolicyFixtures.png }
        ])?.value
        try #require(model.photoAttachments.count == 2)
        model.photoAttachments[1].alt = " Written by hand "

        #expect(try await #require(model.publish()).value == false)
        stub.createNote = { .created(id: "note-1") }
        #expect(try await #require(model.publish()).value)

        #expect(stub.uploads == [ImagePayloadPolicyFixtures.jpeg, ImagePayloadPolicyFixtures.png])
        #expect(stub.altTextContexts == ["Two photos"])
        let media = try #require(stub.mutations.last?.media.unwrapped)
        #expect(media.map(\.alt) == ["Generated description", "Written by hand"])
        #expect(media.map(\.mediumId) == ["medium-1", "medium-2"])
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

    // MARK: - Reply mentions

    @Test func theCursorWaitsAfterTheReplyMention() async {
        let model = ComposeModel(replyToPostId: "parent", services: stub.services)

        await model.reloadReplyContext(currentViewerHandle: nil)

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

        await model.reloadReplyContext(currentViewerHandle: nil)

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

    // MARK: - Language

    @Test func aDetectedLanguageIsSentButNotRemembered() async throws {
        stub.rememberedLanguage = "en"
        let model = ComposeModel(services: stub.services)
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
