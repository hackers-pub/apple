import CoreGraphics
@testable import HackersPub
import Testing

@MainActor
struct HTMLMediaIdentityTests {
    private func item(id: String, url: String) -> MediaItem {
        MediaItem(id: id, url: url, thumbnailUrl: nil, alt: nil, width: nil, height: nil)
    }

    @Test
    func duplicateIDsNeverTakeALaterOriginalSuffixedID() {
        let items = [
            item(id: "photo", url: "https://example.com/a.jpg"),
            item(id: "photo", url: "https://example.com/b.jpg"),
            item(id: "photo#2", url: "https://example.com/c.jpg")
        ]

        let disambiguated = MediaItem.disambiguatedItems(items)
        let ids = disambiguated.map(\.id)

        #expect(ids == ["photo", "photo#3", "photo#2"])
        #expect(Set(ids).count == ids.count)
        #expect(disambiguated.map(\.url) == items.map(\.url))
        #expect(HTMLMediaPager.initialIndex(for: disambiguated[1], in: disambiguated) == 1)
    }

    @Test
    func renderPlanSharesTheReservedIDAllocation() {
        let items = [
            item(id: "photo", url: "https://example.com/a.jpg"),
            item(id: "photo", url: "https://example.com/b.jpg"),
            item(id: "photo#2", url: "https://example.com/c.jpg")
        ]

        let plan = HTMLContentRenderPlan.make(.init(
            html: "<p>media</p>",
            media: items,
            renderMode: .lightweightText,
            renderingContext: .detail,
            hasTapHandler: false,
            sneakPeekPostId: nil,
            sneakPeekShareURL: nil,
            mediaContainerWidth: 320,
            displayScale: 2
        ))

        #expect(plan.media.map(\.id) == ["photo", "photo#3", "photo#2"])
        #expect(plan.media.map(\.id) == MediaItem.disambiguatedItems(items).map(\.id))
        #expect(plan.media.map(\.item.id) == items.map(\.id))
    }

    @Test
    func uniqueIDsAreStableForAlreadyUniqueAndRepeatedDuplicates() {
        #expect(MediaItem.uniqueIDs(for: ["a", "b", "c"]) == ["a", "b", "c"])
        #expect(MediaItem.uniqueIDs(for: ["a", "a", "a", "a#3"]) == ["a", "a#2", "a#4", "a#3"])
        #expect(MediaItem.uniqueIDs(for: ["a#2", "a", "a"]) == ["a#2", "a", "a#3"])
    }
}
