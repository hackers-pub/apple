import Observation

/// Shows a translation of the article on a detail screen. When there is none,
/// asks the server for one once and checks until it is ready.
///
/// `pause()` and `resume()` follow the view, so nothing is checked for a screen
/// that is not there.
@MainActor
@Observable
final class ArticleTranslationModel {
    enum Activity: Equatable {
        /// Looking for a translation, or asking for one.
        case loading
        /// The server is translating.
        case translating
    }

    private struct Target: Equatable {
        let articleID: String
        let language: String
    }

    private enum Step {
        case check
        case request
        /// `requestError` is set when it is unknown whether the server accepted
        /// the request.
        case wait(requestError: UserFacingError?)
    }

    private struct Job {
        let target: Target
        /// Ask even if a translation seems to be under way: it did not finish in
        /// time, and the reader tried again. The server ignores the request
        /// unless that translation is stale.
        let renewsRequest: Bool
        var step = Step.check
    }

    /// Ten minutes in all, then the reader decides.
    static let checkDelays: [Duration] = [2, 3, 5, 8, 13, 20].map { .seconds($0) }
        + Array(repeating: .seconds(30), count: 18)
    /// Checks that may find nothing after a request with an unknown outcome.
    static let uncertainCheckLimit = 5

    private(set) var isShowingTranslation = false
    private(set) var error: ArticleTranslationFailure?
    private var translation: ArticleTranslation?
    private var job: Job?

    @ObservationIgnored private(set) var requestedLanguage: String?
    @ObservationIgnored private var loadedTarget: Target?
    @ObservationIgnored private var overdueTarget: Target?
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Changes when earlier work must no longer have an effect.
    @ObservationIgnored private var run = 0
    @ObservationIgnored private var isPaused = false
    @ObservationIgnored private let service: ArticleTranslationService

    init(service: ArticleTranslationService = .live) {
        self.service = service
    }

    var isLoading: Bool {
        job != nil
    }

    var activity: Activity? {
        switch job?.step {
        case nil: nil
        case .check, .request: .loading
        case .wait: .translating
        }
    }

    /// The translation to show, or `nil` for the original.
    var visibleTranslation: ArticleTranslation? {
        isShowingTranslation ? translation : nil
    }

    var isShowingError: Bool {
        get { error != nil }
        set { if !newValue { error = nil } }
    }

    /// Returns when the translation is shown, failed, or was paused.
    func translate(articleID: String, to language: String) async {
        let target = Target(articleID: articleID, language: language)
        requestedLanguage = language
        error = nil
        isPaused = false
        if job?.target != target {
            cancel()
            if loadedTarget == target, translation != nil {
                isShowingTranslation = true
                return
            }
            job = Job(target: target, renewsRequest: overdueTarget == target)
            overdueTarget = nil
        }
        startIfNeeded()
        await task?.value
    }

    func showOriginal() {
        isShowingTranslation = false
    }

    /// Stops waiting. A request that was already sent is not taken back.
    func cancel() {
        run += 1
        task?.cancel()
        task = nil
        job = nil
    }

    func pause() {
        isPaused = true
        // A request on its way is left alone, so that its outcome stays known.
        if case .request = job?.step { return }
        run += 1
        task?.cancel()
        task = nil
    }

    func resume() {
        isPaused = false
        startIfNeeded()
    }

    /// Forgets translations of an article that changed.
    func reset() {
        cancel()
        translation = nil
        loadedTarget = nil
        overdueTarget = nil
        isShowingTranslation = false
        error = nil
    }

    private func startIfNeeded() {
        guard task == nil, job != nil else { return }
        run += 1
        let run = run
        task = Task { await work(run) }
    }

    private func work(_ run: Int) async {
        do {
            while run == self.run, !isPaused, let job {
                switch job.step {
                case .check:
                    try await check(job, run: run)
                case .request:
                    try await request(job, run: run)
                case let .wait(requestError):
                    try await wait(for: job, requestError: requestError, run: run)
                }
            }
        } catch {
            guard run == self.run else { return }
            if let target = job?.target, error as? ArticleTranslationFailure == .takingLong {
                overdueTarget = target
            }
            job = nil
            if !UserFacingErrorMapper.isCancellation(error) {
                self.error = ArticleTranslationFailure(error)
            }
        }
        if run == self.run {
            task = nil
        }
    }

    private func check(_ job: Job, run: Int) async throws {
        let found = try await fetch(job.target)
        guard run == self.run else { return }
        if let found, !found.isInProgress {
            show(found, for: job.target)
        } else if found != nil, !job.renewsRequest {
            self.job?.step = .wait(requestError: nil)
        } else {
            self.job?.step = .request
        }
    }

    private func request(_ job: Job, run: Int) async throws {
        var requestError: UserFacingError?
        do {
            try await service.request(job.target.articleID, job.target.language)
        } catch let failure as ArticleTranslationFailure {
            throw failure
        } catch where RequestDelivery.mayHaveSucceeded(after: error) {
            requestError = UserFacingErrorMapper.map(error, context: .translation)
        }
        guard run == self.run else { return }
        self.job?.step = .wait(requestError: requestError)
    }

    private func wait(for job: Job, requestError: UserFacingError?, run: Int) async throws {
        var requestError = requestError
        var emptyChecks = 0

        for delay in [.zero] + Self.checkDelays {
            if delay > .zero {
                try await service.sleep(delay)
            }
            guard run == self.run else { return }

            let found: ArticleTranslation?
            do {
                found = try await fetch(job.target)
            } catch {
                guard !UserFacingErrorMapper.isCancellation(error),
                      UserFacingErrorMapper.map(error, context: .translation).isRetryable
                else { throw error }
                continue
            }
            guard run == self.run else { return }

            if let found {
                guard found.isInProgress else {
                    show(found, for: job.target)
                    return
                }
                requestError = nil
                self.job?.step = .wait(requestError: nil)
            } else if let requestError {
                emptyChecks += 1
                if emptyChecks == Self.uncertainCheckLimit { throw requestError }
            } else {
                // The server gave up on a translation that it had started.
                throw ArticleTranslationFailure.failed
            }
        }
        throw ArticleTranslationFailure.takingLong
    }

    /// The server answers with the closest language it has, which may be another
    /// one. That counts as nothing.
    private func fetch(_ target: Target) async throws -> ArticleTranslation? {
        let found = try await service.fetch(target.articleID, target.language)
        return found.flatMap { ArticleTranslationLanguages.matches($0.language, target.language) ? $0 : nil }
    }

    private func show(_ found: ArticleTranslation, for target: Target) {
        translation = found
        loadedTarget = target
        isShowingTranslation = true
        job = nil
    }
}
