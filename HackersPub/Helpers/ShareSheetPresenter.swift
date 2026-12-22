import UIKit

enum ShareSheetPresentationError: Error, Equatable {
    case unavailable

    var userFacingMessage: String {
        NSLocalizedString("share.error.unavailable", comment: "Share sheet cannot be presented")
    }
}

@MainActor
protocol ShareSheetPresenting {
    /// Returns once the sheet is on its way up, or with the reason it is not. The sheet goes to the
    /// window of `sourceView`, then to `window`, then to the window that was used last.
    func present(items: [Any], from sourceView: UIView?, in window: UIWindow?) async -> ShareSheetPresentationError?
}

@MainActor
struct ShareSheetPresentationCaller {
    static let shared = ShareSheetPresentationCaller(presenter: ShareSheetPresenter())

    private let presenter: any ShareSheetPresenting

    init(presenter: any ShareSheetPresenting) {
        self.presenter = presenter
    }

    func present(
        items: [Any],
        from sourceView: UIView? = nil,
        in window: UIWindow? = nil
    ) async -> ShareSheetPresentationError? {
        #if DEBUG
            // The share sheet fetches a preview of every URL it is given.
            let urls = items.compactMap { $0 as? URL }
            if urls.contains(where: E2ELaunchConfiguration.refusesToOpen) { return nil }
        #endif
        return await presenter.present(items: items, from: sourceView, in: window)
    }
}

@MainActor
final class ShareSheetPresenter: ShareSheetPresenting {
    /// With the default pause, up to two seconds.
    static let maximumPauses = 40

    private let frontmostWindow: @MainActor () -> UIWindow?
    private let makeSheet: @MainActor ([Any]) -> UIViewController
    private let pause: @MainActor () async -> Void
    /// The windows whose sheet is being prepared. Each window has at most one sheet.
    private var preparingWindows: Set<ObjectIdentifier> = []
    private let sheets = NSMapTable<UIWindow, UIViewController>.weakToWeakObjects()

    init(
        frontmostWindow: @escaping @MainActor () -> UIWindow? = { SceneDirectory.shared.frontmost?.window },
        makeSheet: @escaping @MainActor ([Any]) -> UIViewController = {
            UIActivityViewController(activityItems: $0, applicationActivities: nil)
        },
        pause: @escaping @MainActor () async -> Void = { try? await Task.sleep(for: .milliseconds(50)) }
    ) {
        self.frontmostWindow = frontmostWindow
        self.makeSheet = makeSheet
        self.pause = pause
    }

    func present(
        items: [Any],
        from sourceView: UIView?,
        in requestedWindow: UIWindow?
    ) async -> ShareSheetPresentationError? {
        guard !items.isEmpty,
              let window = sourceView?.window ?? requestedWindow ?? frontmostWindow(),
              let root = window.rootViewController
        else { return .unavailable }
        // A second tap in the same window needs no second sheet. The first request reports a failure.
        guard !isSheetUp(in: window),
              preparingWindows.insert(ObjectIdentifier(window)).inserted
        else { return nil }
        defer { preparingWindows.remove(ObjectIdentifier(window)) }

        // The menu or sheet the request came from may still be closing.
        guard await wait(until: { Self.canPresent(from: Self.topmostViewController(from: root)) }) else {
            return .unavailable
        }
        let presenter = Self.topmostViewController(from: root)
        let sheet = makeSheet(items)
        sheets.setObject(sheet, forKey: window)
        // iPad shows a popover, which needs an anchor. The source may have scrolled away meanwhile.
        let anchor: UIView = if let sourceView, sourceView.window === window { sourceView } else { presenter.view }
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = anchor
            popover.sourceRect = CGRect(x: anchor.bounds.midX, y: anchor.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        presenter.present(sheet, animated: true)

        // UIKit prepares an activity sheet first and presents it a moment later. It refuses silently.
        return await wait(until: { sheet.presentingViewController != nil }) ? nil : .unavailable
    }

    private func wait(until condition: () -> Bool) async -> Bool {
        for _ in 0 ..< Self.maximumPauses {
            if condition() { return true }
            await pause()
        }
        return condition()
    }

    private func isSheetUp(in window: UIWindow) -> Bool {
        guard let sheet = sheets.object(forKey: window), !sheet.isBeingDismissed else { return false }
        return sheet.presentingViewController?.viewIfLoaded?.window === window
    }

    private static func topmostViewController(from root: UIViewController) -> UIViewController {
        var top = root
        while let next = top.presentedViewController, !next.isBeingDismissed {
            top = next
        }
        return top
    }

    private static func canPresent(from presenter: UIViewController) -> Bool {
        presenter.presentedViewController == nil
            && !presenter.isBeingPresented
            && !presenter.isBeingDismissed
    }
}
