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

    private var visibleScenes: [SceneState] {
        entries.compactMap(\.scene).filter { !$0.isInBackground }
    }

    var frontmost: SceneState? {
        visibleScenes.last ?? entries.last { $0.scene != nil }?.scene
    }

    var isNotificationsListVisible: Bool {
        visibleScenes.contains(where: \.isNotificationsListVisible)
    }

    func didFocus(_ scene: SceneState) {
        entries.removeAll { $0.scene == nil || $0.scene === scene }
        entries.append(Entry(scene: scene))
    }
}
