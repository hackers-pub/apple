import SentrySwift
import SwiftUI
import UIKit

/// The root of one window. Each window owns its navigation and browser sheet.
struct SceneRoot<Content: View>: View {
    @Environment(AuthManager.self) private var authManager
    @Environment(\.scenePhase) private var scenePhase
    @State private var scene = SceneState()
    @ViewBuilder let content: () -> Content

    var body: some View {
        SentryTracedView("Home") {
            #if DEBUG
                E2EPreparationGate { windowContent }
            #else
                windowContent
            #endif
        }
        .onOpenURL(perform: handleURL)
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            guard let url = activity.webpageURL else { return }
            handleURL(url)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            scene.isInBackground = phase == .background
            if phase == .active, scene.id != nil {
                scene.focus()
            }
        }
        .background {
            SceneWindowReader(scene: scene)
        }
    }

    private var windowContent: some View {
        content()
            .environment(scene)
            .environment(scene.navigation)
            .environment(scene.externalURLRouter)
            .environment(\.inAppLinkOpener, SceneLinkOpener(
                authManager: authManager,
                navigationCoordinator: scene.navigation,
                externalURLRouter: scene.externalURLRouter
            ))
            .background {
                if let presentation = BrowserSheetPresentationAdapter(router: scene.externalURLRouter).presentation {
                    BrowserSheetPresenter(presentation: presentation)
                        .id(presentation.id)
                }
            }
    }

    private func handleURL(_ url: URL) {
        DeepLinkNavigator.open(
            url,
            source: .system,
            authManager: authManager,
            navigationCoordinator: scene.navigation,
            externalURLRouter: scene.externalURLRouter
        )
    }
}

private struct BrowserSheetPresenter: View {
    let presentation: BrowserSheetPresentation

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .sheet(
                item: presentation.destinationBinding,
                onDismiss: presentation.onDismiss
            ) { destination in
                InAppBrowserSheetView(url: destination.url)
            }
    }
}

/// Tells the scene state which window it is in and when that window gets focus.
private struct SceneWindowReader: UIViewRepresentable {
    let scene: SceneState

    func makeUIView(context _: Context) -> SceneWindowView {
        SceneWindowView(scene: scene)
    }

    func updateUIView(_: SceneWindowView, context _: Context) {}
}

private final class SceneWindowView: UIView {
    private let scene: SceneState

    init(scene: SceneState) {
        self.scene = scene
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        let name = UIWindow.didBecomeKeyNotification
        NotificationCenter.default.removeObserver(self, name: name, object: nil)
        guard let window, let session = window.windowScene?.session else { return }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidBecomeKey),
            name: name,
            object: window
        )
        // This runs inside a SwiftUI update, which must not change observed state.
        Task { [scene, weak window] in
            scene.attach(id: session.persistentIdentifier, window: window)
        }
    }

    @objc private func windowDidBecomeKey() {
        guard scene.id != nil else { return }
        scene.focus()
    }
}
