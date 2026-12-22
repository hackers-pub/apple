import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit
import WebKit

/// Marks the current document, then ends its WebKit process the way iOS does
/// under memory pressure.
@MainActor
func endContentProcess(of webView: WKWebView) async throws {
    _ = try await webView.evaluateJavaScript("window.isOldDocument = true")
    let selector = NSSelectorFromString("_killWebContentProcess")
    try #require(webView.responds(to: selector))
    webView.perform(selector)
}

/// The first paragraph, or nil while the marked document is still showing.
@MainActor
func reloadedText(in webView: WKWebView) async -> String? {
    try? await webView.evaluateJavaScript(
        "window.isOldDocument ? null : document.querySelector('p')?.textContent"
    ) as? String
}

@MainActor
final class RendererViewHost {
    private let hostController: UIHostingController<AnyView>
    private let window: UIWindow

    init<Content: View>(_ content: Content) {
        hostController = UIHostingController(rootView: AnyView(content))
        guard let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first
        else {
            fatalError("A window scene is required to mount renderer views")
        }
        window = UIWindow(windowScene: windowScene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = hostController
        window.makeKeyAndVisible()
        layout()
    }

    func update<Content: View>(_ content: Content) {
        hostController.rootView = AnyView(content)
        layout()
    }

    func subviews<ViewType: UIView>(ofType _: ViewType.Type) -> [ViewType] {
        allSubviews(in: hostController.view).compactMap { $0 as? ViewType }
    }

    func firstSubview<ViewType: UIView>(
        ofType type: ViewType.Type,
        where predicate: @escaping (ViewType) -> Bool = { _ in true }
    ) async throws -> ViewType {
        var match: ViewType?
        try await waitForRenderer { [weak self] in
            guard let self else { return false }
            self.layout()
            match = self.subviews(ofType: type).first(where: predicate)
            return match != nil
        }
        return try #require(match)
    }

    func close() {
        hostController.rootView = AnyView(EmptyView())
        layout()
        window.isHidden = true
        window.rootViewController = nil
    }

    func layout() {
        hostController.view.frame = window.bounds
        hostController.view.setNeedsLayout()
        hostController.view.layoutIfNeeded()
    }

    private func allSubviews(in view: UIView) -> [UIView] {
        [view] + view.subviews.flatMap(allSubviews(in:))
    }
}

@MainActor
func rendererEnvironment<Content: View>(
    _ content: Content,
    navigationCoordinator: NavigationCoordinator,
    externalURLRouter: ExternalURLRouter
) -> some View {
    content
        .environment(AuthManager.shared)
        .environment(navigationCoordinator)
        .environment(externalURLRouter)
        .environmentObject(FontSettingsManager.shared)
}

@MainActor
func waitForRenderer(
    attempts: Int = 200,
    _ predicate: @escaping @MainActor () async -> Bool
) async throws {
    for _ in 0 ..< attempts {
        if await predicate() {
            return
        }
        try await Task.sleep(for: .milliseconds(10))
    }
    throw RendererLifecycleTimeout()
}

struct RendererLifecycleTimeout: Error {}
