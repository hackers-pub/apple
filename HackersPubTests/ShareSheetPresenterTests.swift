// swiftlint:disable file_length
@testable import HackersPub
import Testing
import UIKit

@MainActor
// swiftlint:disable:next type_body_length
struct ShareSheetPresenterTests {
    @Test func foregroundActiveKeyWindowUsesVisibleTopPresenterAndFallbackPopoverAnchor() async throws {
        let inactiveRoot = UIViewController()
        let activeRoot = UIViewController()
        activeRoot.loadViewIfNeeded()
        activeRoot.view.frame = CGRect(x: 0, y: 0, width: 320, height: 640)

        let activityFactory = FakeActivityFactory()
        let driver = FakePresentationDriver()
        let presenter = ShareSheetPresenter(
            sceneProvider: FakeSceneProvider(scenes: [
                FakeScene(
                    activationState: .background,
                    windows: [FakeWindow(isKeyWindow: true, rootViewController: inactiveRoot)]
                ),
                FakeScene(
                    activationState: .foregroundActive,
                    windows: [FakeWindow(isKeyWindow: true, rootViewController: activeRoot)]
                )
            ]),
            activityFactory: activityFactory,
            presentationDriver: driver
        )

        let task = makePresentationTask(presenter, url: "https://hackers.pub")
        await allowPresenterToAdvance()

        #expect(driver.lastPresenter === activeRoot)
        let activity = try #require(activityFactory.latest)
        let configuration = try #require(activity.popoverConfiguration)
        #expect(configuration.sourceView === activeRoot.view)
        #expect(configuration.sourceRect == CGRect(x: 160, y: 320, width: 0, height: 0))
        #expect(configuration.arrowDirections.isEmpty)

        activity.completeActivity()
        try expectSuccess(await boundedValue(of: task, "visible top presentation"))
    }

    @Test func inactiveSceneAndMissingPresenterRemainPendingUntilAvailabilityEvents() async throws {
        let root = UIViewController()
        let window = MutableFakeWindow(isKeyWindow: true, rootViewController: nil)
        let scene = MutableFakeScene(activationState: .background, windows: [window])
        let sceneProvider = FakeSceneProvider(scenes: [scene])
        let eventObserver = FakePresentationEventObserver()
        let activityFactory = FakeActivityFactory()
        let driver = FakePresentationDriver()
        let presenter = ShareSheetPresenter(
            sceneProvider: sceneProvider,
            activityFactory: activityFactory,
            presentationDriver: driver,
            eventObserver: eventObserver
        )

        let task = makePresentationTask(presenter, url: "https://hackers.pub")
        await allowPresenterToAdvance()
        #expect(driver.presentedCount == 0)

        scene.activationState = .foregroundActive
        eventObserver.fire()
        await allowPresenterToAdvance()
        #expect(driver.presentedCount == 0)

        window.rootViewController = root
        eventObserver.fire()
        await allowPresenterToAdvance()
        #expect(driver.lastPresenter === root)

        activityFactory.latest?.completeActivity()
        try expectSuccess(await boundedValue(of: task, "presentation after availability events"))
    }

    @Test func presentedAlertAboveSelectedNavigationTabIsThePresentationTarget() async throws {
        let leaf = StubTransitionViewController()
        let navigationController = UINavigationController(rootViewController: leaf)
        let tabController = UITabBarController()
        tabController.setViewControllers([UIViewController(), navigationController], animated: false)
        tabController.selectedViewController = navigationController

        let alert = UIAlertController(title: "Failure", message: nil, preferredStyle: .alert)
        leaf.stubPresentedViewController = alert

        let factory = FakeActivityFactory(completesOnObservation: true)
        let driver = FakePresentationDriver()
        let presenter = ShareSheetPresenter(
            sceneProvider: FakeSceneProvider(scenes: [
                FakeScene(
                    activationState: .foregroundActive,
                    windows: [FakeWindow(isKeyWindow: true, rootViewController: tabController)]
                )
            ]),
            activityFactory: factory,
            presentationDriver: driver
        )

        let result = try await boundedValue(
            of: makePresentationTask(presenter, url: "https://hackers.pub"),
            "presentation above the alert"
        )

        #expect(driver.lastPresenter === alert)
        expectSuccess(result)
    }

    @Test func iPadPopoverUsesTheSuppliedViewAndItsLocalCenterRect() async throws {
        let root = UIViewController()
        root.loadViewIfNeeded()
        let window = try makeTestWindow(frame: CGRect(x: 0, y: 0, width: 500, height: 700))
        window.rootViewController = root
        window.makeKeyAndVisible()
        let sourceView = UIView(frame: CGRect(x: 20, y: 30, width: 120, height: 80))
        root.view.addSubview(sourceView)

        let factory = FakeActivityFactory()
        let presenter = ShareSheetPresenter(
            sceneProvider: FakeSceneProvider(scenes: [
                FakeScene(
                    activationState: .foregroundActive,
                    windows: [
                        FakeWindow(
                            isKeyWindow: true,
                            rootViewController: root,
                            uiWindow: window
                        )
                    ]
                )
            ]),
            activityFactory: factory,
            presentationDriver: FakePresentationDriver()
        )

        let task = Task { @MainActor in
            try await presenter.present(items: [URL(string: "https://hackers.pub")!], from: sourceView)
        }
        await allowPresenterToAdvance()

        let activity = try #require(factory.latest)
        let configuration = try #require(activity.popoverConfiguration)
        #expect(configuration.sourceView === sourceView)
        #expect(configuration.sourceRect == CGRect(x: 60, y: 40, width: 0, height: 0))
        activity.completeActivity()
        try expectSuccess(await boundedValue(of: task, "iPad popover presentation"))
    }

    @Test func failedPresentationIsReturnedToTheCallerForVisibleErrorHandling() async throws {
        let root = UIViewController()
        let client = ShareSheetPresenter(
            sceneProvider: FakeSceneProvider(scenes: [
                FakeScene(
                    activationState: .foregroundActive,
                    windows: [FakeWindow(isKeyWindow: true, rootViewController: root)]
                )
            ]),
            activityFactory: FakeActivityFactory(),
            presentationDriver: FakePresentationDriver(shouldFail: true)
        )
        let caller = ShareSheetPresentationCaller(presenter: client)

        let url = try #require(URL(string: "https://hackers.pub"))
        let failure = try await boundedResult(
            of: Task { @MainActor () throws -> ShareSheetPresentationError? in
                await caller.present(items: [url])
            },
            "caller-visible presentation failure"
        ).get()

        #expect(failure == .presentationFailed)
        guard let message = failure?.userFacingMessage else {
            Issue.record("Expected a user-facing error message")
            return
        }
        #expect(!message.isEmpty)
    }

    @Test func twoDifferentRequestsPromoteInFIFOOrderAfterBothDismissalSignals() async throws {
        let root = UIViewController()
        let factory = FakeActivityFactory()
        let driver = FakePresentationDriver()
        let presenter = makeForegroundPresenter(root: root, factory: factory, driver: driver)

        let firstTask = makePresentationTask(presenter, url: "https://hackers.pub/one")
        defer { firstTask.cancel() }
        guard await waitUntil("first request presentation", until: { driver.presentedCount == 1 }) else { return }
        let secondTask = makePresentationTask(presenter, url: "https://hackers.pub/two")
        defer { secondTask.cancel() }
        guard await waitUntil("second request admission", until: { presenter.pendingRequestCount == 1 }) else {
            return
        }
        #expect(driver.presentedCount == 1)

        let firstActivity = try #require(factory.latest)
        firstActivity.completeActivity()
        firstActivity.dismissPresentation()
        await allowPresenterToAdvance()

        try expectSuccess(await boundedValue(of: firstTask, "first FIFO request"))
        #expect(driver.presentedCount == 2)

        let secondActivity = try #require(factory.latest)
        secondActivity.completeActivity()
        try expectSuccess(await boundedValue(of: secondTask, "second FIFO request"))
        #expect(driver.presentedCount == 2)
    }

    @Test func duplicatePayloadsCoalesceIntoOnePresentationAndResolveEveryCaller() async throws {
        let root = UIViewController()
        let factory = FakeActivityFactory()
        let driver = FakePresentationDriver()
        let presenter = makeForegroundPresenter(root: root, factory: factory, driver: driver)

        let firstTask = makePresentationTask(presenter, url: "https://hackers.pub/same")
        let secondTask = makePresentationTask(presenter, url: "https://hackers.pub/same")
        await allowPresenterToAdvance()
        #expect(driver.presentedCount == 1)

        factory.latest?.completeActivity()

        try expectSuccess(await boundedValue(of: firstTask, "first coalesced caller"))
        try expectSuccess(await boundedValue(of: secondTask, "second coalesced caller"))
        #expect(driver.presentedCount == 1)
    }

    @Test func cancellingAQueuedCallerRemovesItAndResumesCancellationError() async {
        let root = UIViewController()
        let scene = MutableFakeScene(
            activationState: .background,
            windows: [FakeWindow(isKeyWindow: true, rootViewController: root)]
        )
        let events = FakePresentationEventObserver()
        let factory = FakeActivityFactory()
        let driver = FakePresentationDriver()
        let presenter = ShareSheetPresenter(
            sceneProvider: FakeSceneProvider(scenes: [scene]),
            activityFactory: factory,
            presentationDriver: driver,
            eventObserver: events
        )

        let task = makePresentationTask(presenter, url: "https://hackers.pub/cancelled")
        await allowPresenterToAdvance()
        task.cancel()
        await allowPresenterToAdvance()

        let cancelledResult = await boundedResult(of: task, "cancelled queued caller")
        guard case .failure(is CancellationError) = cancelledResult else {
            Issue.record("Expected a queued request to resume with CancellationError")
            return
        }

        scene.activationState = .foregroundActive
        events.fire()
        await allowPresenterToAdvance()
        #expect(driver.presentedCount == 0)
    }

    @Test func cancellingTheActiveCallerDismissesItBeforeTheNextRequestPromotes() async throws {
        let root = UIViewController()
        let factory = FakeActivityFactory()
        let driver = FakePresentationDriver()
        let presenter = makeForegroundPresenter(root: root, factory: factory, driver: driver)

        let activeTask = makePresentationTask(presenter, url: "https://hackers.pub/active")
        defer { activeTask.cancel() }
        guard await waitUntil("active request presentation", until: { driver.presentedCount == 1 }) else { return }
        let queuedTask = makePresentationTask(presenter, url: "https://hackers.pub/queued")
        defer { queuedTask.cancel() }
        guard await waitUntil("queued request admission", until: { presenter.pendingRequestCount == 1 }) else {
            return
        }

        let activeActivity = try #require(factory.latest)
        activeTask.cancel()
        await allowPresenterToAdvance()

        #expect(activeActivity.dismissed)
        let activeResult = await boundedResult(of: activeTask, "cancelled active caller")
        guard case .failure(is CancellationError) = activeResult else {
            Issue.record("Expected an active request to resume with CancellationError")
            return
        }
        #expect(driver.presentedCount == 1)

        activeActivity.dismissPresentation()
        await allowPresenterToAdvance()
        #expect(driver.presentedCount == 2)

        factory.latest?.completeActivity()
        try expectSuccess(await boundedValue(of: queuedTask, "queued caller after cancellation"))
    }

    @Test func boundedPendingQueueReturnsLocalizedTypedOverflowInsteadOfDroppingARequest() async throws {
        let root = UIViewController()
        let scene = MutableFakeScene(
            activationState: .background,
            windows: [FakeWindow(isKeyWindow: true, rootViewController: root)]
        )
        let presenter = ShareSheetPresenter(
            sceneProvider: FakeSceneProvider(scenes: [scene]),
            activityFactory: FakeActivityFactory(),
            presentationDriver: FakePresentationDriver(),
            eventObserver: FakePresentationEventObserver()
        )

        let pendingTasks = (0 ..< ShareSheetPresenter.pendingQueueCapacity).map { index in
            makePresentationTask(presenter, url: "https://hackers.pub/pending/\(index)")
        }
        defer { pendingTasks.forEach { $0.cancel() } }
        guard await waitUntil(
            "admission of every pending request",
            until: { presenter.pendingRequestCount == ShareSheetPresenter.pendingQueueCapacity }
        ) else {
            return
        }

        let overflow = try await boundedValue(
            of: makePresentationTask(presenter, url: "https://hackers.pub/overflow"),
            "overflow request"
        )
        expectFailure(overflow, .queueFull)
        #expect(!(ShareSheetPresentationError.queueFull.userFacingMessage).isEmpty)

        pendingTasks.forEach { $0.cancel() }
        await allowPresenterToAdvance()
        for task in pendingTasks {
            let result = await boundedResult(of: task, "cancelled pending request")
            guard case .failure(is CancellationError) = result else {
                Issue.record("Expected every cancelled pending request to finish")
                continue
            }
        }
    }

    @Test func presentationDriverRejectsPresenterWithoutWindow() {
        let presenter = UIViewController()
        let driver = UIKitShareSheetPresentationDriver()

        #expect(throws: ShareSheetPresentationError.presentationFailed) {
            try driver.present(FakeActivityController(), from: presenter)
        }
    }

    @Test func presentationDriverRejectsPresenterAlreadyPresenting() async throws {
        let root = UIViewController()
        let window = try makeTestWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640))
        window.rootViewController = root
        window.makeKeyAndVisible()

        let existing = UIViewController()
        root.present(existing, animated: false)
        await Task.yield()
        #expect(root.presentedViewController === existing)

        let driver = UIKitShareSheetPresentationDriver()
        #expect(throws: ShareSheetPresentationError.presentationFailed) {
            try driver.present(FakeActivityController(), from: root)
        }
    }

    @Test func presentationDriverRejectsMidTransitionPresenter() throws {
        let root = StubTransitionViewController()
        let window = try makeTestWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640))
        window.rootViewController = root
        window.makeKeyAndVisible()

        let driver = UIKitShareSheetPresentationDriver()

        root.stubIsBeingDismissed = true
        #expect(throws: ShareSheetPresentationError.presentationFailed) {
            try driver.present(FakeActivityController(), from: root)
        }

        root.stubIsBeingDismissed = false
        root.stubIsBeingPresented = true
        #expect(throws: ShareSheetPresentationError.presentationFailed) {
            try driver.present(FakeActivityController(), from: root)
        }
    }

    @Test func presentationDriverRejectsSilentUIKitRefusalPostFlight() throws {
        let root = SilentRefusalViewController()
        let window = try makeTestWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 640))
        window.rootViewController = root
        window.makeKeyAndVisible()

        let driver = UIKitShareSheetPresentationDriver()
        #expect(throws: ShareSheetPresentationError.presentationFailed) {
            try driver.present(FakeActivityController(), from: root)
        }
        #expect(root.presentCallCount == 1)
    }

    @Test func failedPresentationClearsActiveRequestAndAdvancesToNextQueuedRequest() async throws {
        let root = UIViewController()
        let scene = MutableFakeScene(
            activationState: .background,
            windows: [FakeWindow(isKeyWindow: true, rootViewController: root)]
        )
        let events = FakePresentationEventObserver()
        let factory = FakeActivityFactory()
        let driver = FakePresentationDriver(failFirst: 1)
        let presenter = ShareSheetPresenter(
            sceneProvider: FakeSceneProvider(scenes: [scene]),
            activityFactory: factory,
            presentationDriver: driver,
            eventObserver: events
        )

        let firstTask = makePresentationTask(presenter, url: "https://hackers.pub/conflict")
        defer { firstTask.cancel() }
        // Admission order decides which request the driver fails, so admit the
        // first request before spawning the second.
        guard await waitUntil("first request admission", until: { presenter.pendingRequestCount == 1 }) else {
            return
        }
        let secondTask = makePresentationTask(presenter, url: "https://hackers.pub/next")
        defer { secondTask.cancel() }
        guard await waitUntil("second request admission", until: { presenter.pendingRequestCount == 2 }) else {
            return
        }
        #expect(driver.attemptedCount == 0)

        scene.activationState = .foregroundActive
        events.fire()
        guard await waitUntil(
            "one failed attempt followed by one presentation",
            until: { driver.attemptedCount == 2 && driver.presentedCount == 1 }
        ) else {
            return
        }

        expectFailure(try await boundedValue(of: firstTask, "first (failed) request"), .presentationFailed)
        #expect(driver.attemptedCount == 2)
        #expect(driver.presentedCount == 1)

        // Complete the activity that was actually presented, not merely the
        // most recently created one.
        let presentedActivity = try #require(driver.lastPresentedActivity)
        #expect(factory.activities.count == 2)
        presentedActivity.completeActivity()
        try expectSuccess(await boundedValue(of: secondTask, "second request"))

        let thirdTask = makePresentationTask(presenter, url: "https://hackers.pub/after-recovery")
        defer { thirdTask.cancel() }
        guard await waitUntil("third request presentation", until: { driver.presentedCount == 2 }) else {
            return
        }
        #expect(driver.presentedCount == 2)
        let thirdActivity = try #require(driver.lastPresentedActivity)
        #expect(thirdActivity !== presentedActivity)
        thirdActivity.completeActivity()
        try expectSuccess(await boundedValue(of: thirdTask, "third request"))
    }

    @Test func midDismissalChildDefersPresentationUntilTransitionCompletes() async throws {
        let root = StubTransitionViewController()
        let dismissingChild = StubTransitionViewController()
        let coordinator = FakeTransitionCoordinator()
        dismissingChild.stubIsBeingDismissed = true
        dismissingChild.stubTransitionCoordinator = coordinator
        root.stubPresentedViewController = dismissingChild

        let factory = FakeActivityFactory()
        let driver = FakePresentationDriver()
        let presenter = ShareSheetPresenter(
            sceneProvider: FakeSceneProvider(scenes: [
                FakeScene(
                    activationState: .foregroundActive,
                    windows: [FakeWindow(isKeyWindow: true, rootViewController: root)]
                )
            ]),
            activityFactory: factory,
            presentationDriver: driver,
            transitionRetryDelay: .milliseconds(250),
            maxTransitionRetries: 5
        )

        let task = makePresentationTask(presenter, url: "https://hackers.pub/deferred")
        await allowPresenterToAdvance()

        #expect(driver.presentedCount == 0)
        #expect(coordinator.completionCount == 1)

        dismissingChild.stubIsBeingDismissed = false
        dismissingChild.stubTransitionCoordinator = nil
        root.stubPresentedViewController = nil
        coordinator.complete()
        await allowPresenterToAdvance()

        #expect(driver.presentedCount == 1)
        #expect(driver.lastPresenter === root)

        factory.latest?.completeActivity()
        try expectSuccess(await boundedValue(of: task, "deferred presentation"))
    }

    @Test func acceptedCoordinatorOutlastsPollingBudgetUntilItsTransitionCompletes() async throws {
        let root = StubTransitionViewController()
        let dismissingChild = StubTransitionViewController()
        let coordinator = FakeTransitionCoordinator()
        dismissingChild.stubIsBeingDismissed = true
        dismissingChild.stubTransitionCoordinator = coordinator
        root.stubPresentedViewController = dismissingChild

        let factory = FakeActivityFactory()
        let driver = FakePresentationDriver()
        let presenter = ShareSheetPresenter(
            sceneProvider: FakeSceneProvider(scenes: [
                FakeScene(
                    activationState: .foregroundActive,
                    windows: [FakeWindow(isKeyWindow: true, rootViewController: root)]
                )
            ]),
            activityFactory: factory,
            presentationDriver: driver,
            transitionRetryDelay: .milliseconds(5),
            maxTransitionRetries: 3,
            coordinatedTransitionTimeout: .seconds(30)
        )

        let outcome = PresentationOutcome()
        let task = makePresentationTask(presenter, url: "https://hackers.pub/interactive", outcome: outcome)
        defer { task.cancel() }

        // Well past the polling budget (3 x 5 ms). An accepted coordinator must
        // not be abandoned by the short poll.
        try await Task.sleep(for: .milliseconds(300))
        #expect(!outcome.isFinished)
        #expect(driver.presentedCount == 0)
        #expect(coordinator.completionCount == 1)

        dismissingChild.stubIsBeingDismissed = false
        dismissingChild.stubTransitionCoordinator = nil
        root.stubPresentedViewController = nil
        coordinator.complete()
        guard await waitUntil("presentation after the coordinated transition", until: {
            driver.presentedCount == 1
        }) else {
            return
        }

        let activity = try #require(driver.lastPresentedActivity)
        activity.completeActivity()
        try expectSuccess(await boundedValue(of: task, "coordinated presentation"))
    }

    @Test func acceptedCoordinatorThatNeverCompletesFailsAtWatchdogAndAdvancesQueue() async throws {
        let root = StubTransitionViewController()
        let stuckChild = StubTransitionViewController()
        let coordinator = FakeTransitionCoordinator()
        stuckChild.stubIsBeingDismissed = true
        stuckChild.stubTransitionCoordinator = coordinator
        root.stubPresentedViewController = stuckChild

        let factory = FakeActivityFactory()
        let driver = FakePresentationDriver()
        let presenter = ShareSheetPresenter(
            sceneProvider: FakeSceneProvider(scenes: [
                FakeScene(
                    activationState: .foregroundActive,
                    windows: [FakeWindow(isKeyWindow: true, rootViewController: root)]
                )
            ]),
            activityFactory: factory,
            presentationDriver: driver,
            transitionRetryDelay: .milliseconds(5),
            maxTransitionRetries: 3,
            coordinatedTransitionTimeout: .milliseconds(100)
        )

        let stuckTask = makePresentationTask(presenter, url: "https://hackers.pub/never-completes")
        defer { stuckTask.cancel() }
        expectFailure(
            try await boundedValue(of: stuckTask, "watchdog failure", timeout: .seconds(5)),
            .presentationFailed
        )
        #expect(driver.presentedCount == 0)
        #expect(coordinator.completionCount == 1)

        stuckChild.stubIsBeingDismissed = false
        stuckChild.stubTransitionCoordinator = nil
        root.stubPresentedViewController = nil

        let recoveredTask = makePresentationTask(presenter, url: "https://hackers.pub/after-watchdog")
        defer { recoveredTask.cancel() }
        guard await waitUntil("presentation after the watchdog", until: { driver.presentedCount == 1 }) else {
            return
        }
        let activity = try #require(driver.lastPresentedActivity)
        activity.completeActivity()
        try expectSuccess(await boundedValue(of: recoveredTask, "request after the watchdog"))
    }

    @Test func stuckTransitionFailsAfterBoundedRetriesAndAdvancesQueueWithoutWedging() async throws {
        let root = StubTransitionViewController()
        let stuckChild = StubTransitionViewController()
        stuckChild.stubIsBeingDismissed = true
        root.stubPresentedViewController = stuckChild

        let factory = FakeActivityFactory()
        let driver = FakePresentationDriver()
        let presenter = ShareSheetPresenter(
            sceneProvider: FakeSceneProvider(scenes: [
                FakeScene(
                    activationState: .foregroundActive,
                    windows: [FakeWindow(isKeyWindow: true, rootViewController: root)]
                )
            ]),
            activityFactory: factory,
            presentationDriver: driver,
            transitionRetryDelay: .milliseconds(5),
            maxTransitionRetries: 3
        )

        let stuckTask = makePresentationTask(presenter, url: "https://hackers.pub/stuck")
        expectFailure(try await boundedValue(of: stuckTask, "stuck transition failure"), .presentationFailed)
        #expect(driver.presentedCount == 0)

        stuckChild.stubIsBeingDismissed = false
        root.stubPresentedViewController = nil

        let recoveredTask = makePresentationTask(presenter, url: "https://hackers.pub/recovered")
        await allowPresenterToAdvance()
        #expect(driver.presentedCount == 1)
        #expect(driver.lastPresenter === root)

        factory.latest?.completeActivity()
        try expectSuccess(await boundedValue(of: recoveredTask, "recovered request"))
    }

    @Test func unpresentedActivityControllerDismissInvokesCompletionImmediately() throws {
        let controller = UIKitShareSheetActivityController(
            items: [try #require(URL(string: "https://hackers.pub"))]
        )
        #expect(controller.viewController.presentingViewController == nil)
        #expect(!controller.viewController.isBeingPresented)

        var completionInvoked = false
        controller.dismiss(animated: false) {
            completionInvoked = true
        }
        #expect(completionInvoked)
    }

    @Test func cancellingActiveUnpresentedUIKitActivityControllerAdvancesQueueWithoutWedging() async {
        let root = UIViewController()
        let driver = FakePresentationDriver()
        let presenter = ShareSheetPresenter(
            sceneProvider: FakeSceneProvider(scenes: [
                FakeScene(
                    activationState: .foregroundActive,
                    windows: [FakeWindow(isKeyWindow: true, rootViewController: root)]
                )
            ]),
            activityFactory: UIKitActivityFactoryForTesting(),
            presentationDriver: driver
        )

        let activeTask = makePresentationTask(presenter, url: "https://hackers.pub/unpresented-active")
        await allowPresenterToAdvance()
        let queuedTask = makePresentationTask(presenter, url: "https://hackers.pub/unpresented-queued")
        await allowPresenterToAdvance()
        #expect(driver.presentedCount == 1)

        activeTask.cancel()
        await allowPresenterToAdvance()

        let activeResult = await boundedResult(of: activeTask, "cancelled unpresented active request")
        guard case .failure(_ as CancellationError) = activeResult else {
            Issue.record("Expected cancelled active request to resume with CancellationError")
            return
        }
        #expect(driver.presentedCount == 2)

        queuedTask.cancel()
        await allowPresenterToAdvance()
        _ = await boundedResult(of: queuedTask, "cancelled unpresented queued request")
    }
}

@MainActor
private func makeForegroundPresenter(
    root: UIViewController,
    factory: FakeActivityFactory,
    driver: FakePresentationDriver
) -> ShareSheetPresenter {
    ShareSheetPresenter(
        sceneProvider: FakeSceneProvider(scenes: [
            FakeScene(
                activationState: .foregroundActive,
                windows: [FakeWindow(isKeyWindow: true, rootViewController: root)]
            )
        ]),
        activityFactory: factory,
        presentationDriver: driver
    )
}

@MainActor
private func makePresentationTask(
    _ presenter: ShareSheetPresenter,
    url: String,
    outcome: PresentationOutcome? = nil
) -> Task<ShareSheetPresentationResult, Error> {
    Task { @MainActor in
        defer { outcome?.isFinished = true }
        return try await presenter.present(items: [URL(string: url)!])
    }
}

/// Upper bound for any single awaited fake event. A missing event fails the
/// test with a named issue instead of hanging the run.
private let fakeEventTimeout: Duration = .seconds(5)

@MainActor
private final class PresentationOutcome {
    var isFinished = false
}

@MainActor
private final class TimeoutFlag {
    var didTimeOut = false
}

/// Awaits `task`, cancelling it and recording an issue if it does not finish
/// within `timeout`. Cancellation resumes presenter waiters, so this returns.
@MainActor
private func boundedResult<Success: Sendable>(
    of task: Task<Success, Error>,
    _ label: String,
    timeout: Duration = fakeEventTimeout,
    sourceLocation: SourceLocation = #_sourceLocation
) async -> Result<Success, Error> {
    let flag = TimeoutFlag()
    let watchdog = Task { @MainActor in
        do {
            try await Task.sleep(for: timeout)
        } catch {
            return
        }
        flag.didTimeOut = true
        task.cancel()
    }
    let result = await task.result
    watchdog.cancel()
    if flag.didTimeOut {
        Issue.record("Timed out after \(timeout) waiting for \(label)", sourceLocation: sourceLocation)
    }
    return result
}

@MainActor
private func boundedValue(
    of task: Task<ShareSheetPresentationResult, Error>,
    _ label: String,
    timeout: Duration = fakeEventTimeout,
    sourceLocation: SourceLocation = #_sourceLocation
) async throws -> ShareSheetPresentationResult {
    try await boundedResult(of: task, label, timeout: timeout, sourceLocation: sourceLocation).get()
}

/// Polls `condition` until it holds, recording an issue naming the missing
/// event if it does not hold within `timeout`.
@MainActor
private func waitUntil(
    _ label: String,
    timeout: Duration = fakeEventTimeout,
    sourceLocation: SourceLocation = #_sourceLocation,
    until condition: () -> Bool
) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: timeout)
    while !condition() {
        if clock.now >= deadline {
            Issue.record("Timed out after \(timeout) waiting for \(label)", sourceLocation: sourceLocation)
            return false
        }
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(1))
    }
    return true
}

private func allowPresenterToAdvance() async {
    await Task.yield()
    await Task.yield()
}

private func expectSuccess(_ result: ShareSheetPresentationResult) {
    guard case .success = result else {
        Issue.record("Expected share presentation to succeed, got \(result)")
        return
    }
}

private func expectFailure(
    _ result: ShareSheetPresentationResult,
    _ expectedError: ShareSheetPresentationError
) {
    guard case let .failure(error) = result else {
        Issue.record("Expected share presentation to fail with \(expectedError), got \(result)")
        return
    }
    #expect(error == expectedError)
}

@MainActor
private final class FakeSceneProvider: ShareSheetSceneProviding {
    let scenes: [any ShareSheetScene]

    init(scenes: [any ShareSheetScene]) {
        self.scenes = scenes
    }
}

@MainActor
private struct FakeScene: ShareSheetScene {
    let activationState: UIScene.ActivationState
    let windows: [any ShareSheetWindow]
}

@MainActor
private final class MutableFakeScene: ShareSheetScene {
    var activationState: UIScene.ActivationState
    let windows: [any ShareSheetWindow]

    init(activationState: UIScene.ActivationState, windows: [any ShareSheetWindow]) {
        self.activationState = activationState
        self.windows = windows
    }
}

@MainActor
private struct FakeWindow: ShareSheetWindow {
    let isKeyWindow: Bool
    let rootViewController: UIViewController?
    let isVisible: Bool
    let uiWindow: UIWindow?

    init(
        isKeyWindow: Bool,
        rootViewController: UIViewController?,
        isVisible: Bool = true,
        uiWindow: UIWindow? = nil
    ) {
        self.isKeyWindow = isKeyWindow
        self.rootViewController = rootViewController
        self.isVisible = isVisible
        self.uiWindow = uiWindow
    }
}

@MainActor
private final class MutableFakeWindow: ShareSheetWindow {
    var isKeyWindow: Bool
    var rootViewController: UIViewController?
    var isVisible: Bool
    var uiWindow: UIWindow?

    init(
        isKeyWindow: Bool,
        rootViewController: UIViewController?,
        isVisible: Bool = true,
        uiWindow: UIWindow? = nil
    ) {
        self.isKeyWindow = isKeyWindow
        self.rootViewController = rootViewController
        self.isVisible = isVisible
        self.uiWindow = uiWindow
    }
}

@MainActor
private final class FakePresentationEventObserver: ShareSheetPresentationEventObserving {
    private var handler: (@MainActor @Sendable () -> Void)?

    func beginObserving(_ handler: @escaping @MainActor @Sendable () -> Void) {
        self.handler = handler
    }

    func fire() {
        handler?()
    }
}

@MainActor
private final class FakeActivityFactory: ShareSheetActivityFactory {
    private(set) var activities: [FakeActivityController] = []
    private let completesOnObservation: Bool

    init(completesOnObservation: Bool = false) {
        self.completesOnObservation = completesOnObservation
    }

    var latest: FakeActivityController? {
        activities.last
    }

    func makeActivityController(items _: [Any]) -> any ShareSheetActivityController {
        let activity = FakeActivityController(completesOnObservation: completesOnObservation)
        activities.append(activity)
        return activity
    }
}

@MainActor
private final class FakeActivityController: ShareSheetActivityController {
    struct PopoverConfiguration {
        let sourceView: UIView
        let sourceRect: CGRect
        let arrowDirections: UIPopoverArrowDirection
    }

    let viewController = UIViewController()
    private(set) var popoverConfiguration: PopoverConfiguration?
    private let completesOnObservation: Bool
    private var completion: (@MainActor @Sendable () -> Void)?
    private var dismissal: (@MainActor @Sendable () -> Void)?
    private var dismissCompletion: (@MainActor @Sendable () -> Void)?
    private(set) var dismissed = false

    init(completesOnObservation: Bool = false) {
        self.completesOnObservation = completesOnObservation
    }

    func configurePopover(
        sourceView: UIView,
        sourceRect: CGRect,
        arrowDirections: UIPopoverArrowDirection
    ) {
        popoverConfiguration = PopoverConfiguration(
            sourceView: sourceView,
            sourceRect: sourceRect,
            arrowDirections: arrowDirections
        )
    }

    func setCompletionHandler(_ completion: @escaping @MainActor @Sendable () -> Void) {
        self.completion = completion
    }

    func setDismissalHandler(_ dismissal: @escaping @MainActor @Sendable () -> Void) {
        self.dismissal = dismissal
    }

    func activateDismissalObservation() {
        if completesOnObservation {
            completeActivity()
        }
    }

    func dismiss(
        animated _: Bool,
        completion: @escaping @MainActor @Sendable () -> Void
    ) {
        dismissed = true
        dismissCompletion = completion
    }

    func completeActivity() {
        completion?()
    }

    func dismissPresentation() {
        dismissal?()
        dismissCompletion?()
        dismissCompletion = nil
    }
}

@MainActor
private final class FakePresentationDriver: ShareSheetPresentationDriving {
    let shouldFail: Bool
    private var remainingFailures: Int
    private(set) var lastPresenter: UIViewController?
    private(set) var lastPresentedActivity: FakeActivityController?
    private(set) var presentedCount = 0
    private(set) var attemptedCount = 0

    init(shouldFail: Bool = false, failFirst: Int = 0) {
        self.shouldFail = shouldFail
        remainingFailures = failFirst
    }

    func present(
        _ activity: any ShareSheetActivityController,
        from presenter: UIViewController
    ) throws {
        attemptedCount += 1
        if shouldFail {
            throw PresentationFailure.rejected
        }
        if remainingFailures > 0 {
            remainingFailures -= 1
            throw ShareSheetPresentationError.presentationFailed
        }
        lastPresenter = presenter
        lastPresentedActivity = activity as? FakeActivityController
        presentedCount += 1
    }

    private enum PresentationFailure: Error {
        case rejected
    }
}

@MainActor
private struct UIKitActivityFactoryForTesting: ShareSheetActivityFactory {
    func makeActivityController(items: [Any]) -> any ShareSheetActivityController {
        UIKitShareSheetActivityController(items: items)
    }
}

@MainActor
private final class StubTransitionViewController: UIViewController {
    var stubIsBeingPresented = false
    var stubIsBeingDismissed = false
    var stubPresentedViewController: UIViewController?
    var stubTransitionCoordinator: (any UIViewControllerTransitionCoordinator)?

    override var isBeingPresented: Bool { stubIsBeingPresented }
    override var isBeingDismissed: Bool { stubIsBeingDismissed }
    override var presentedViewController: UIViewController? { stubPresentedViewController }
    override var transitionCoordinator: (any UIViewControllerTransitionCoordinator)? {
        stubTransitionCoordinator
    }
}

@MainActor
private final class SilentRefusalViewController: UIViewController {
    private(set) var presentCallCount = 0

    override func present(
        _: UIViewController,
        animated _: Bool,
        completion _: (() -> Void)? = nil
    ) {
        presentCallCount += 1
    }
}

@MainActor
private final class FakeTransitionCoordinator: NSObject, UIViewControllerTransitionCoordinator {
    private var completions: [(any UIViewControllerTransitionCoordinatorContext) -> Void] = []

    var completionCount: Int { completions.count }

    func complete() {
        let pending = completions
        completions.removeAll()
        for completion in pending {
            completion(self)
        }
    }

    var isAnimated: Bool { true }
    var presentationStyle: UIModalPresentationStyle { .pageSheet }
    var initiallyInteractive: Bool { false }
    var isInterruptible: Bool { false }
    var isInteractive: Bool { false }
    var isCancelled: Bool { false }
    var transitionDuration: TimeInterval { 0.25 }
    var percentComplete: CGFloat { 0 }
    var completionVelocity: CGFloat { 1 }
    var completionCurve: UIView.AnimationCurve { .easeInOut }
    var containerView: UIView { UIView() }
    var targetTransform: CGAffineTransform { .identity }

    func viewController(forKey _: UITransitionContextViewControllerKey) -> UIViewController? { nil }
    func view(forKey _: UITransitionContextViewKey) -> UIView? { nil }

    func animate(
        alongsideTransition _: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
        completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?
    ) -> Bool {
        if let completion {
            completions.append(completion)
        }
        return true
    }

    func animateAlongsideTransition(
        in _: UIView?,
        animation _: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
        completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?
    ) -> Bool {
        if let completion {
            completions.append(completion)
        }
        return true
    }

    func notifyWhenInteractionEnds(
        _: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void
    ) {}
    func notifyWhenInteractionChanges(
        _: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void
    ) {}
}

@MainActor
private func makeTestWindow(frame: CGRect) throws -> UIWindow {
    let windowScene = try #require(
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    )
    let window = UIWindow(windowScene: windowScene)
    window.frame = frame
    return window
}
