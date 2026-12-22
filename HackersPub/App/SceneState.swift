import SwiftUI
import UIKit

/// What belongs to one window: its navigation, its browser sheet and its identity.
@MainActor
@Observable
final class SceneState {
    let navigation = NavigationCoordinator()
    let externalURLRouter = ExternalURLRouter()

    /// The scene session's persistent identifier, or `nil` until the content is in a window.
    private(set) var id: String?

    @ObservationIgnored private(set) weak var window: UIWindow?
    @ObservationIgnored var isInBackground = false
    @ObservationIgnored var isNotificationsListVisible = false
    @ObservationIgnored private let directory: SceneDirectory

    init(directory: SceneDirectory = .shared) {
        self.directory = directory
    }

    func attach(id: String, window: UIWindow? = nil) {
        self.id = id
        self.window = window
        focus()
    }

    /// Leaves nothing of the previous account on screen.
    func reset() {
        navigation.reset()
        externalURLRouter.closeAll()
    }

    /// Call when the user turns to this window.
    func focus() {
        directory.didFocus(self)
    }
}

/// The open windows, for events that arrive without one.
@MainActor
final class SceneDirectory {
    static let shared = SceneDirectory()

    private struct Entry {
        weak var scene: SceneState?
    }

    /// The most recently focused scene is last.
    private var entries: [Entry] = []

    var scenes: [SceneState] {
        entries.compactMap(\.scene)
    }

    private var visibleScenes: [SceneState] {
        scenes.filter { !$0.isInBackground }
    }

    var frontmost: SceneState? {
        visibleScenes.last ?? scenes.last
    }

    var isNotificationsListVisible: Bool {
        visibleScenes.contains(where: \.isNotificationsListVisible)
    }

    func didFocus(_ scene: SceneState) {
        entries.removeAll { $0.scene == nil || $0.scene === scene }
        entries.append(Entry(scene: scene))
    }
}
