import Foundation
@testable import HackersPub
import SwiftUI
import Testing

/// Answers from a script. Each wait lasts until the test sends a tick.
@MainActor
private final class TranslationServer {
    var answers: [Result<ArticleTranslation?, any Error>] = []
    var requestResult: Result<Void, any Error> = .success(())
    private(set) var fetches = 0
    private(set) var requests: [String] = []
    private(set) var sleeps: [Duration] = []
    private(set) var cancelledSleeps = 0
    private let ticks = AsyncStream<Void>.makeStream()
    private var heldRequest: CheckedContinuation<Void, Never>?
    var holdsRequest = false

    var service: ArticleTranslationService {
        ArticleTranslationService(
            fetch: { [self] _, _ in
                fetches += 1
                // The last answer repeats.
                return try (answers.count > 1 ? answers.removeFirst() : answers[0]).get()
            },
            request: { [self] _, language in
                requests.append(language)
                if holdsRequest { await withCheckedContinuation { heldRequest = $0 } }
                try requestResult.get()
            },
            sleep: { [self] duration in
                sleeps.append(duration)
                for await _ in ticks.stream { break }
                if Task.isCancelled {
                    cancelledSleeps += 1
                    throw CancellationError()
                }
            }
        )
    }

    func tick(_ count: Int = 1) async {
        for _ in 0 ..< count { ticks.continuation.yield() }
        await drain()
    }

    func answerRequest() async {
        heldRequest?.resume()
        heldRequest = nil
        await drain()
    }

    func drain() async {
        for _ in 0 ..< 200 { await Task.yield() }
    }
}

private func version(_ language: String, inProgress: Bool = false) -> Result<ArticleTranslation?, any Error> {
    .success(ArticleTranslation(language: language, title: language, content: "", isInProgress: inProgress))
}

@MainActor
struct ArticleTranslationModelTests {
    private let server = TranslationServer()

    private func start(_ model: ArticleTranslationModel, _ language: String = "ko") async -> Task<Void, Never> {
        let task = Task { await model.translate(articleID: "article", to: language) }
        await server.drain()
        return task
    }

    @Test
    func aStoredTranslationIsShownWithoutARequest() async {
        server.answers = [version("ko")]
        let model = ArticleTranslationModel(service: server.service)

        await start(model).value

        #expect(model.visibleTranslation?.language == "ko")
        #expect(server.requests.isEmpty)
        #expect(!model.isLoading)
    }

    @Test
    func aMissingTranslationIsRequestedOnceAndAwaited() async {
        // The server answers with the original while there is no translation.
        server.answers = [version("en"), version("ko", inProgress: true), version("ko", inProgress: true), version("ko")]
        let model = ArticleTranslationModel(service: server.service)

        let task = await start(model)
        #expect(server.requests == ["ko"])
        #expect(model.activity == .translating)
        #expect(model.visibleTranslation == nil, "An unfinished version still holds the original text")

        await server.tick(2)
        await task.value
        #expect(model.visibleTranslation?.title == "ko")
        #expect(server.requests == ["ko"])
        #expect(server.sleeps == [.seconds(2), .seconds(3)])
        #expect(model.activity == nil)
    }

    @Test
    func aTranslationUnderWayIsAwaitedWithoutARequest() async {
        server.answers = [version("ko", inProgress: true)]
        let model = ArticleTranslationModel(service: server.service)

        _ = await start(model)
        #expect(model.activity == .translating)
        #expect(server.requests.isEmpty)
        model.cancel()
        #expect(!model.isLoading)
    }

    @Test
    func waitingIsBoundedAndOnlyTheReaderCanAskAgain() async {
        server.answers = [version("ko", inProgress: true)]
        let model = ArticleTranslationModel(service: server.service)
        let task = await start(model)

        await server.tick(ArticleTranslationModel.checkDelays.count)
        await task.value
        #expect(model.error == .takingLong)
        #expect(model.error?.isRetryable == true)
        #expect(server.sleeps == ArticleTranslationModel.checkDelays)
        #expect(server.sleeps.reduce(.zero, +) <= .seconds(600))
        #expect(server.requests.isEmpty)

        // The server restarts a translation that got stuck only on a new request.
        _ = await start(model)
        #expect(server.requests == ["ko"])
        model.cancel()
    }

    @Test
    func anUncertainRequestIsCheckedAndNotRepeated() async {
        server.answers = [version("en"), version("en"), version("en"), version("ko", inProgress: true), version("ko")]
        server.requestResult = .failure(URLError(.timedOut))
        let model = ArticleTranslationModel(service: server.service)

        let task = await start(model)
        await server.tick(3)
        await task.value

        #expect(model.visibleTranslation?.language == "ko")
        #expect(server.requests == ["ko"])
        #expect(model.error == nil)
    }

    @Test
    func anUncertainRequestThatNeverShowsUpEndsWithItsError() async {
        server.answers = [version("en")]
        server.requestResult = .failure(URLError(.networkConnectionLost))
        let model = ArticleTranslationModel(service: server.service)

        let task = await start(model)
        await server.tick(ArticleTranslationModel.uncertainCheckLimit - 1)
        await task.value

        #expect(model.error == .other(UserFacingError(category: .offline, context: .translation)))
        #expect(server.requests == ["ko"])
    }

    @Test
    func aRequestThatWasNeverSentFailsAtOnce() async {
        server.answers = [version("en")]
        server.requestResult = .failure(URLError(.notConnectedToInternet))
        let model = ArticleTranslationModel(service: server.service)

        await start(model).value

        #expect(model.error == .other(UserFacingError(category: .offline, context: .translation)))
        #expect(server.fetches == 1)
    }

    @Test
    func aTranslationThatVanishesHasFailed() async {
        server.answers = [version("ko", inProgress: true), version("ko", inProgress: true), version("en")]
        let model = ArticleTranslationModel(service: server.service)

        let task = await start(model)
        await server.tick()
        await task.value

        #expect(model.error == .failed)
        #expect(model.visibleTranslation == nil)
    }

    @Test
    func aPassingNetworkErrorDoesNotEndTheWait() async {
        server.answers = [version("ko", inProgress: true), .failure(URLError(.timedOut)), version("ko")]
        let model = ArticleTranslationModel(service: server.service)

        let task = await start(model)
        await server.tick()
        await task.value

        #expect(model.visibleTranslation?.language == "ko")
    }

    @Test
    func checkingFollowsTheView() async {
        server.answers = [version("ko", inProgress: true)]
        let model = ArticleTranslationModel(service: server.service)
        _ = await start(model)

        model.pause()
        await server.drain()
        #expect(server.cancelledSleeps == 1)
        let fetches = server.fetches
        await server.drain()
        #expect(server.fetches == fetches)
        #expect(model.isLoading)

        server.answers = [version("ko")]
        model.resume()
        await server.drain()
        #expect(model.visibleTranslation?.language == "ko")
        #expect(server.requests.isEmpty)
    }

    @Test
    func leavingDuringTheRequestNeitherRepeatsNorChecks() async {
        server.answers = [version("en"), version("ko")]
        server.holdsRequest = true
        let model = ArticleTranslationModel(service: server.service)
        _ = await start(model)

        model.pause()
        await server.answerRequest()
        #expect(server.fetches == 1)

        model.resume()
        await server.drain()
        #expect(model.visibleTranslation?.language == "ko")
        #expect(server.requests == ["ko"])
    }

    @Test
    func tappingTwiceJoinsTheSameWork() async {
        server.answers = [version("en"), version("ko")]
        server.holdsRequest = true
        let model = ArticleTranslationModel(service: server.service)
        _ = await start(model)
        _ = await start(model)
        await server.answerRequest()

        #expect(server.requests == ["ko"])
        #expect(model.visibleTranslation?.language == "ko")
    }

    @Test
    func anotherLanguageReplacesTheFirst() async {
        server.answers = [version("ko", inProgress: true)]
        let model = ArticleTranslationModel(service: server.service)
        let first = await start(model)
        server.answers = [version("ja")]

        await start(model, "ja").value
        await first.value

        #expect(model.visibleTranslation?.language == "ja")
        #expect(server.cancelledSleeps == 1)
    }

    @Test
    func aChangedArticleForgetsItsTranslation() async {
        server.answers = [version("ko")]
        let model = ArticleTranslationModel(service: server.service)
        await start(model).value

        model.reset()

        #expect(model.visibleTranslation == nil)
        await start(model).value
        #expect(server.fetches == 2)
    }

    @Test
    func theControlStopsAndRestartsTheWait() async throws {
        server.answers = [version("ko", inProgress: true)]
        let model = ArticleTranslationModel(service: server.service)
        // As on the article screen, where the layout can swap one copy of the control for another.
        let control = ViewThatFits(in: .horizontal) {
            HStack { ArticleTranslationControl(model: model, articleID: "article", originalLanguage: "en") }
            VStack { ArticleTranslationControl(model: model, articleID: "article", originalLanguage: "en") }
        }
        .modifier(ArticleTranslationSupport(model: model, articleID: "article"))
        let host = RendererViewHost(control)
        defer { host.close() }
        try await Task.sleep(for: .milliseconds(100))
        _ = await start(model)

        host.update(Text(verbatim: "Another screen"))
        try await waitForRenderer { server.cancelledSleeps == 1 }
        let fetches = server.fetches

        host.update(control)
        try await waitForRenderer { server.fetches > fetches }
        #expect(server.requests.isEmpty)
        model.cancel()
    }

    // MARK: - Refusals and languages

    @Test
    func refusalsAreMappedAndNotRetried() async {
        let cases: [(any Error, ArticleTranslationFailure)] = [
            (refusal(signedOut: true), .signInRequired),
            (refusal(reason: "DISABLED"), .disabledByAuthor),
            (refusal(reason: "SAME_LANGUAGE"), .sameLanguage),
            (refusal(path: "targetLanguage"), .unsupportedLanguage),
            (refusal(path: "articleId"), .other(UserFacingError(category: .notFound, context: .translation)))
        ]
        for (error, expected) in cases {
            let server = TranslationServer()
            server.answers = [version("en")]
            server.requestResult = .failure(error)
            let model = ArticleTranslationModel(service: server.service)

            await model.translate(articleID: "article", to: "ko")

            #expect(model.error == expected)
            #expect(model.error?.isRetryable == false)
            #expect(server.fetches == 1)
        }
    }

    private func refusal(signedOut: Bool = false, reason: String? = nil, path: String? = nil) -> any Error {
        ArticleTranslationService.refusal(
            isNotAuthenticated: signedOut,
            notAllowedReason: reason,
            invalidInputPath: path
        )
    }

    @Test(arguments: [
        ("ko", "ko-KR", true), ("en-GB", "en", true), ("zh-CN", "zh-Hans", true), ("zh-TW", "zh-Hant", true),
        ("zh-TW", "zh-HK", true), ("zh-CN", "zh-TW", false), ("en", "ko", false), ("", "ko", false), ("", "", false)
    ])
    func languagesMatchByLanguageAndScript(first: String, second: String, expected: Bool) {
        #expect(ArticleTranslationLanguages.matches(first, second) == expected)
    }

    @Test
    func suggestionsKeepChineseScriptsApartAndLeaveOutTheOriginal() {
        #expect(
            ArticleTranslationLanguages.suggested(
                preferred: ["ko-KR", "zh-Hant-TW", "zh-Hans", "en-GB", "ko"],
                current: Locale(identifier: "ja_JP"),
                excluding: "en-US"
            ) == ["ko", "zh-TW", "zh-CN", "ja"]
        )
    }

    /// The Translate button is hidden then.
    @Test
    func thereIsNothingToSuggestToSomeoneWhoReadsOnlyTheOriginal() {
        #expect(
            ArticleTranslationLanguages.suggested(
                preferred: ["en-US"],
                current: Locale(identifier: "en_US"),
                excluding: "en"
            ).isEmpty
        )
    }
}
