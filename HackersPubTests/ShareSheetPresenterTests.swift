@testable import HackersPub
import Testing
import UIKit

@MainActor
struct ShareSheetPresenterTests {
    private let items: [Any] = ["Shared text"]
    private let root = StubViewController()
    private let window: UIWindow

    init() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.rootViewController = root
        window.isHidden = false
    }

    @Test func presentsOnTheFrontmostWindowWithACenteredAnchor() async {
        #expect(await makePresenter().present(items: items, from: nil, in: nil) == nil)

        #expect(root.presentCount == 1)
        #expect(root.anchorView === root.view)
        #expect(root.anchorRect == CGRect(x: root.view.bounds.midX, y: root.view.bounds.midY, width: 0, height: 0))
    }

    @Test func aSourceViewChoosesItsOwnWindowAndAnchorsThePopover() async {
        let source = UIView(frame: CGRect(x: 20, y: 30, width: 120, height: 80))
        root.view.addSubview(source)
        let presenter = ShareSheetPresenter(frontmostWindow: { nil }, makeSheet: Self.makeSheet, pause: {})

        #expect(await presenter.present(items: items, from: source, in: nil) == nil)
        #expect(root.anchorView === source)
        #expect(root.anchorRect == CGRect(x: 60, y: 40, width: 0, height: 0))
    }

    @Test func aSourceViewThatLeftItsWindowFallsBackToTheFrontmostWindow() async {
        #expect(await makePresenter().present(items: items, from: UIView(), in: nil) == nil)
        #expect(root.anchorView === root.view)
    }

    @Test func presentsAboveAnAlreadyPresentedViewController() async {
        let alert = StubViewController()
        root.present(alert, animated: false)
        // UIKit needs the run loop to present on a controller that has just appeared.
        let presenter = makePresenter(pause: { try? await Task.sleep(for: .milliseconds(10)) })

        #expect(await presenter.present(items: items, from: nil, in: nil) == nil)
        #expect(root.presentCount == 1)
        #expect(alert.presentCount == 1)
    }

    @Test func aSecondRequestWhileTheSheetIsUpDoesNothing() async {
        let presenter = makePresenter()
        #expect(await presenter.present(items: items, from: nil, in: nil) == nil)
        #expect(await presenter.present(items: items, from: nil, in: nil) == nil)
        #expect(root.presentCount == 1)
    }

    /// UIKit presents an activity sheet only after preparing it.
    @Test func waitsForALateSheetAndIgnoresATapInTheMeantime() async {
        root.defersPresentation = true
        var pauses = 0
        var secondTap: ShareSheetPresentationError? = .unavailable
        var presenter: ShareSheetPresenter?
        presenter = makePresenter(pause: { [root, items] in
            pauses += 1
            if pauses == 1 { secondTap = await presenter?.present(items: items, from: nil, in: nil) }
            if pauses == 3 { root.finishDeferredPresentation() }
        })

        #expect(await presenter?.present(items: items, from: nil, in: nil) == nil)
        #expect(pauses == 3)
        #expect(secondTap == nil)
        #expect(root.presentCount == 1)
        presenter = nil
    }

    /// Two windows can share at the same time, each with its own sheet.
    @Test func anotherWindowGetsItsOwnSheetWhileTheFirstIsBeingPrepared() async throws {
        let otherRoot = StubViewController()
        let otherWindow = UIWindow(windowScene: try #require(window.windowScene))
        otherWindow.rootViewController = otherRoot
        otherWindow.isHidden = false
        root.defersPresentation = true
        var pauses = 0
        var otherResults: [ShareSheetPresentationError?] = []
        var presenter: ShareSheetPresenter?
        presenter = makePresenter(pause: { [root, items] in
            pauses += 1
            if pauses == 1 {
                await otherResults.append(presenter?.present(items: items, from: nil, in: otherWindow))
                #expect(otherRoot.presentCount == 1)
                // Its sheet is up, and says nothing about the first window.
                await otherResults.append(presenter?.present(items: items, from: nil, in: otherWindow))
                root.finishDeferredPresentation()
            }
        })

        #expect(await presenter?.present(items: items, from: nil, in: window) == nil)
        #expect(otherResults == [nil, nil])
        #expect(root.presentCount == 1)
        #expect(otherRoot.presentCount == 1)
        presenter = nil
    }

    @Test func aWindowThatCannotPresentReportsItWhileAnotherIsBusy() async throws {
        let busyRoot = StubViewController()
        busyRoot.stubIsBeingPresented = true
        let otherWindow = UIWindow(windowScene: try #require(window.windowScene))
        otherWindow.rootViewController = busyRoot
        root.defersPresentation = true
        var pauses = 0
        var result: ShareSheetPresentationError?
        var presenter: ShareSheetPresenter?
        presenter = makePresenter(pause: { [root, items] in
            pauses += 1
            if pauses == 1 {
                result = await presenter?.present(items: items, from: nil, in: otherWindow)
                root.finishDeferredPresentation()
            }
        })

        #expect(await presenter?.present(items: items, from: nil, in: window) == nil)
        #expect(result == .unavailable)
        presenter = nil
    }

    @Test func waitsForAClosingMenuBeforePresenting() async {
        let menu = StubViewController()
        menu.stubIsBeingDismissed = true
        root.stubPresented = menu
        var pauses = 0
        let presenter = makePresenter(pause: { [root] in
            pauses += 1
            #expect(root.presentCount == 0)
            if pauses == 3 { root.stubPresented = nil }
        })

        #expect(await presenter.present(items: items, from: nil, in: nil) == nil)
        #expect(pauses == 3)
        #expect(root.presentCount == 1)
    }

    @Test func givesUpOnATransitionThatNeverEndsAndWorksAgainAfterwards() async {
        let presenter = makePresenter()
        root.stubIsBeingPresented = true
        #expect(await presenter.present(items: items, from: nil, in: nil) == .unavailable)
        #expect(root.presentCount == 0)

        root.stubIsBeingPresented = false
        #expect(await presenter.present(items: items, from: nil, in: nil) == nil)
        #expect(root.presentCount == 1)
    }

    @Test func reportsWhatCannotBePresented() async {
        #expect(await makePresenter().present(items: [], from: nil, in: nil) == .unavailable)
        #expect(await ShareSheetPresenter(frontmostWindow: { nil }, makeSheet: Self.makeSheet, pause: {})
            .present(items: items, from: nil, in: nil) == .unavailable)

        // UIKit refuses without an error.
        root.defersPresentation = true
        #expect(await makePresenter().present(items: items, from: nil, in: nil) == .unavailable)
    }

    @Test func theSystemSheetComesUp() async {
        let presenter = ShareSheetPresenter(frontmostWindow: { [window] in window })
        #expect(await presenter.present(items: items, from: nil, in: nil) == nil)
        #expect(root.presentedViewController is UIActivityViewController)
    }

    private func makePresenter(pause: @escaping @MainActor () async -> Void = {}) -> ShareSheetPresenter {
        ShareSheetPresenter(frontmostWindow: { [window] in window }, makeSheet: Self.makeSheet, pause: pause)
    }

    private static func makeSheet(_: [Any]) -> UIViewController {
        let sheet = UIViewController()
        sheet.modalPresentationStyle = .popover
        return sheet
    }
}

/// Presents without animation, so that no test waits for UIKit, and records the anchor.
private final class StubViewController: UIViewController {
    var stubPresented: UIViewController?
    var stubIsBeingPresented = false
    var stubIsBeingDismissed = false
    var defersPresentation = false
    private(set) var presentCount = 0
    private(set) var anchorView: UIView?
    private(set) var anchorRect: CGRect?
    private var deferred: UIViewController?

    override var presentedViewController: UIViewController? { stubPresented ?? super.presentedViewController }
    override var isBeingPresented: Bool { stubIsBeingPresented }
    override var isBeingDismissed: Bool { stubIsBeingDismissed }

    override func present(_ controller: UIViewController, animated _: Bool, completion: (() -> Void)? = nil) {
        presentCount += 1
        anchorView = controller.popoverPresentationController?.sourceView
        anchorRect = controller.popoverPresentationController?.sourceRect
        if defersPresentation {
            deferred = controller
        } else {
            super.present(controller, animated: false, completion: completion)
        }
    }

    func finishDeferredPresentation() {
        guard let deferred else { return }
        self.deferred = nil
        super.present(deferred, animated: false)
    }
}
