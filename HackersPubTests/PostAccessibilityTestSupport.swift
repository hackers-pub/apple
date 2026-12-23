@testable import HackersPub
import SwiftUI
import Testing
import UIKit

/// SwiftUI builds its accessibility tree only while an assistive technology or UI
/// automation is on. This is the switch that UI automation uses.
@MainActor
private enum UIAutomation {
    private typealias Getter = @convention(c) () -> Int32
    private typealias Setter = @convention(c) (Int32) -> Void

    private static let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW)

    /// Returns the earlier value, or `nil` if the switch does not exist.
    static func set(_ value: Int32) -> Int32? {
        guard let getter = dlsym(library, "_AXSAutomationEnabled"),
              let setter = dlsym(library, "_AXSSetAutomationEnabled")
        else {
            return nil
        }
        let previous = unsafeBitCast(getter, to: Getter.self)()
        unsafeBitCast(setter, to: Setter.self)(value)
        return previous
    }
}

/// Shows a view to a signed-in viewer in a window and reads its accessibility tree.
@MainActor
final class PostViewHost {
    private let window: UIWindow
    private let controller: UIHostingController<AnyView>
    private let previousAutomation: Int32
    let navigation = NavigationCoordinator()

    convenience init(
        _ view: some View,
        width: CGFloat,
        textSize: UIContentSizeCategory = .large
    ) throws {
        try self.init(
            ScrollView {
                view
                    .frame(width: width)
            },
            textSize: textSize
        )
    }

    /// Shows a whole screen, which scrolls itself.
    init(
        _ screen: some View,
        textSize: UIContentSizeCategory = .large,
        store: PostInteractionStore = PostInteractionStore()
    ) throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        previousAutomation = try #require(UIAutomation.set(1))
        let authManager = AuthManager(authenticatedSessionToken: "session") { _ in throw CancellationError() }
        controller = UIHostingController(rootView: AnyView(
            screen
                .environment(authManager)
                .environment(navigation)
                .environment(ExternalURLRouter())
                .environment(\.postInteractionStore, store)
                .environmentObject(FontSettingsManager.shared)
        ))
        window = UIWindow(windowScene: scene)
        window.traitOverrides.preferredContentSizeCategory = textSize
        window.rootViewController = controller
        window.isHidden = false
        window.layoutIfNeeded()
    }

    func close() {
        _ = UIAutomation.set(previousAutomation)
        window.isHidden = true
        window.rootViewController = nil
    }

    var elements: [NSObject] {
        Self.elements(in: controller.view)
    }

    var buttons: [NSObject] {
        elements.filter { $0.accessibilityTraits.contains(.button) }
    }

    var windowBounds: CGRect {
        window.bounds
    }

    var scrollView: UIScrollView? {
        Self.scrollView(in: controller.view)
    }

    /// Scrolls as a finger does, so that SwiftUI takes it for the reader's own.
    func scroll(to offset: CGFloat) async throws {
        let scrollView = try #require(scrollView)
        scrollView.delegate?.scrollViewWillBeginDragging?(scrollView)
        let start = scrollView.contentOffset.y
        for step in 1 ... 20 {
            scrollView.contentOffset.y = start + (offset - start) * CGFloat(step) / 20
            try await Task.sleep(for: .milliseconds(17))
        }
        scrollView.delegate?.scrollViewDidEndDragging?(scrollView, willDecelerate: false)
        try await settleLayout()
    }

    /// Lets rows that measure their text reach their final height.
    func settleLayout() async throws {
        for _ in 0 ..< 30 {
            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(17))
        }
    }

    private static func scrollView(in view: UIView) -> UIScrollView? {
        if let scrollView = view as? UIScrollView {
            return scrollView
        }
        return view.subviews.lazy.compactMap { scrollView(in: $0) }.first
    }

    func element(id: String) -> NSObject? {
        let identifier = #selector(getter: UIAccessibilityIdentification.accessibilityIdentifier)
        return elements.first {
            // SwiftUI's elements have identifiers but do not declare the protocol.
            $0.responds(to: identifier) && $0.perform(identifier)?.takeUnretainedValue() as? String == id
        }
    }

    func element(label: String) -> NSObject? {
        elements.first { $0.accessibilityLabel == label }
    }

    /// Waits for the tree to show something, for five seconds at most.
    func settle(until condition: () -> Bool) async throws {
        for _ in 0 ..< 250 where !condition() {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(condition())
    }

    private static func elements(in object: NSObject) -> [NSObject] {
        if object.isAccessibilityElement {
            return [object]
        }
        if let view = object as? UIView, view.isHidden || view.accessibilityElementsHidden {
            return []
        }
        let children = object.accessibilityElements?.compactMap { $0 as? NSObject }
            ?? (object as? UIView)?.subviews ?? []
        return children.flatMap(elements)
    }
}
