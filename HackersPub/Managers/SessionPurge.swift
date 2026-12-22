import Foundation
import Kingfisher

/// One thing to erase when a session ends. The step gets the account that was signed in, or nil when the
/// server never confirmed it. A step may run again if the app quit halfway.
///
/// AuthManager itself clears the credential, the Apollo cache, the shared stores and, through the push
/// coordinator, delivered notifications.
struct SessionPurgeStep {
    let name: String
    /// Whether the step waits for the person to give the account up. A session that expired or was
    /// replaced by another account must not cost them unsaved writing.
    var requiresChosenEnd = false
    let run: @MainActor (CachedAccountIdentity?) async -> Void
}

@MainActor
extension SessionPurgeStep {
    /// The quick steps come first, so that they are done before the signed-out interface appears.
    static var all: [SessionPurgeStep] {
        [
            .windows(),
            .recentSearches(),
            .recoveryDrafts(),
            .urlCache(),
            .images()
        ]
    }

    static func windows(_ directory: SceneDirectory = .shared) -> SessionPurgeStep {
        SessionPurgeStep(name: "windows") { _ in
            directory.scenes.forEach { $0.reset() }
        }
    }

    static func recentSearches(_ defaults: UserDefaults = .standard) -> SessionPurgeStep {
        SessionPurgeStep(name: "recentSearches") { account in
            SearchRecentStore.purge(accountID: account?.id, defaults: defaults)
        }
    }

    static func recoveryDrafts(_ store: RecoveryDraftStore = .shared) -> SessionPurgeStep {
        SessionPurgeStep(name: "recoveryDrafts", requiresChosenEnd: true) { account in
            guard let account else { return }
            await store.purge(accountID: account.id)
        }
    }

    static func urlCache(_ cache: URLCache = .shared) -> SessionPurgeStep {
        SessionPurgeStep(name: "urlCache") { _ in
            cache.removeAllCachedResponses()
        }
    }

    static func images(_ cache: ImageCache = KingfisherManager.shared.cache) -> SessionPurgeStep {
        SessionPurgeStep(name: "images") { _ in
            cache.clearMemoryCache()
            await cache.clearDiskCache()
        }
    }
}
