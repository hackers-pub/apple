import Foundation
@testable import HackersPub
import Kingfisher
import Testing
import UIKit

@MainActor
struct SessionPurgeTests {
    @Test func everyWindowForgetsItsScreens() async {
        let directory = SceneDirectory()
        let scenes = [SceneState(directory: directory), SceneState(directory: directory)]
        for (index, scene) in scenes.enumerated() {
            scene.attach(id: "\(index)")
            scene.navigation.navigateToPost(id: "secret", on: .news)
            scene.navigation.navigateToProfile(handle: "bob@hackers.pub", on: .explore)
            scene.navigation.openSearch(query: "secret")
            scene.navigation.presentRootError(.signInVerificationFailed)
            scene.externalURLRouter.openInApp(URL(string: "http://localhost/secret")!)
        }
        scenes[1].isInBackground = true

        await SessionPurgeStep.windows(directory).run(nil)

        for scene in scenes {
            #expect(scene.navigation.paths.isEmpty)
            #expect(scene.navigation.requestedSearch == nil)
            #expect(scene.navigation.rootError == nil)
            #expect(scene.externalURLRouter.destination == nil)
        }
    }

    @Test func recentSearchesAreForgotten() async throws {
        let suite = "SessionPurgeTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let alice = CachedAccountIdentity(
            id: "alice", uuid: "alice", username: "alice", handle: "@alice@hackers.pub", avatarURL: nil
        )
        for accountID in ["alice", "bob", nil] {
            SearchRecentStore(defaults: defaults, accountID: accountID).record("secret")
        }

        await SessionPurgeStep.recentSearches(defaults).run(alice)
        #expect(SearchRecentStore(defaults: defaults, accountID: "alice").searches.isEmpty)
        #expect(SearchRecentStore(defaults: defaults, accountID: "bob").searches == ["secret"])
        #expect(SearchRecentStore(defaults: defaults).searches == ["secret"])

        // The server never confirmed the account, so its searches were kept as a guest's.
        await SessionPurgeStep.recentSearches(defaults).run(nil)
        #expect(SearchRecentStore(defaults: defaults).searches.isEmpty)
    }

    @Test func cachedResponsesAndImagesAreErased() async throws {
        let request = URLRequest(url: URL(string: "https://remote.example/secret")!)
        let cache = URLCache(memoryCapacity: 1_000_000, diskCapacity: 0)
        let response = URLResponse(url: request.url!, mimeType: nil, expectedContentLength: 1, textEncodingName: nil)
        cache.storeCachedResponse(CachedURLResponse(response: response, data: Data([1])), for: request)
        #expect(cache.cachedResponse(for: request) != nil)

        let images = ImageCache(name: UUID().uuidString)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }
        try await images.store(image, original: image.pngData(), forKey: "secret", toDisk: true)
        #expect(images.imageCachedType(forKey: "secret") == .memory)
        images.clearMemoryCache()
        #expect(images.imageCachedType(forKey: "secret") == .disk)

        await SessionPurgeStep.urlCache(cache).run(nil)
        await SessionPurgeStep.images(images).run(nil)

        #expect(cache.cachedResponse(for: request) == nil)
        #expect(!images.isCached(forKey: "secret"))
    }
}
