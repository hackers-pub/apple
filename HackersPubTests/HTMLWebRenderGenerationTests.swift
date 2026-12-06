import CoreGraphics
import Foundation
@testable import HackersPub
import SwiftUI
import Testing
import UIKit
import WebKit

@MainActor
struct HTMLWebRenderGenerationTests {
    @Test
    func coordinatorRejectsOldNavigationAndHeightMessagesForSameContentKey() {
        var measuredHeight: CGFloat = 0
        let parent = HTMLWebView(
            html: "<p>same content</p>",
            height: Binding(
                get: { measuredHeight },
                set: { measuredHeight = $0 }
            )
        )
        let coordinator = parent.makeCoordinator()
        let key = HTMLContentKey(
            measurementVersion: 7,
            html: "<p>same content \(UUID().uuidString)</p>",
            fontName: "System",
            sizeMultiplier: 1,
            useSystemDynamicType: true,
            dynamicTypeSize: .large,
            availableWidth: 320
        )
        let oldNavigation = NSObject()
        let currentNavigation = NSObject()

        let oldRender = coordinator.beginRender(for: key)
        coordinator.bindNavigationIdentity(oldNavigation, to: oldRender)
        let currentRender = coordinator.beginRender(for: key)
        coordinator.bindNavigationIdentity(currentNavigation, to: currentRender)

        #expect(coordinator.renderToken(forFinishedNavigationIdentity: oldNavigation) == nil)
        #expect(coordinator.renderToken(forFinishedNavigationIdentity: currentNavigation) == currentRender)

        let oldHeightMessage: [String: Any] = ["generation": oldRender.generation, "width": 320, "height": 111]
        #expect(!coordinator.processHeightMessageBody(oldHeightMessage))
        #expect(measuredHeight == 0)

        let currentHeightMessage: [String: Any] = ["generation": currentRender.generation, "width": 320, "height": 222]
        #expect(coordinator.processHeightMessageBody(currentHeightMessage))
        #expect(measuredHeight == 222)
        #expect(HTMLHeightCache.shared.height(for: key) == 222)

        coordinator.detach()

        let detachedHeightMessage: [String: Any] = ["generation": currentRender.generation, "width": 320, "height": 333]
        #expect(!coordinator.processHeightMessageBody(detachedHeightMessage))
        #expect(measuredHeight == 222)
    }

    @Test
    func measurementScriptCarriesTheExplicitRenderGeneration() {
        let source = HTMLWebViewScriptBuilder.source(
            suppressLongPressInteractions: false,
            pressToTapThresholdMs: 450,
            renderGeneration: 42
        )

        #expect(source.contains("generation: 42"))
        #expect(source.contains("height: computedDocumentHeight()"))
        #expect(!source.contains("__RENDER_GENERATION__"))
    }

    @Test
    func coordinatorDefersInitialLoadWhileWidthIsZeroAndLoadsOnceWhenLaidOut() {
        var measuredHeight: CGFloat = 0
        let html = "<p>deferred-\(UUID().uuidString)</p>"
        let parent = HTMLWebView(
            html: html,
            height: Binding(
                get: { measuredHeight },
                set: { measuredHeight = $0 }
            )
        )
        let coordinator = parent.makeCoordinator()
        let webView = LayoutObservingHTMLWebView(
            frame: .zero,
            configuration: HTMLWebSecurityConfiguration.make()
        )
        coordinator.webView = webView
        webView.onWidthChange = { [weak coordinator] width in
            coordinator?.handleLayoutWidthChange(width)
        }

        let input = HTMLWebView.Coordinator.RenderInput(
            documentKey: HTMLWebDocumentKey(
                measurementVersion: 7,
                html: html,
                fontName: "System",
                sizeMultiplier: 1,
                useSystemDynamicType: true,
                dynamicTypeSize: .large,
                suppressLongPressInteractions: false
            ),
            fontSize: 17,
            cssFontFamily: "-apple-system"
        )

        coordinator.syncRender(input: input, in: webView)
        #expect(coordinator.documentLoadCount == 0)
        #expect(coordinator.pendingRenderInput == input)
        #expect(webView.configuration.userContentController.userScripts.isEmpty)

        webView.frame = CGRect(x: 0, y: 0, width: 320, height: 120)
        webView.setNeedsLayout()
        webView.layoutIfNeeded()

        #expect(coordinator.documentLoadCount == 1)
        #expect(coordinator.pendingRenderInput == nil)
        #expect(coordinator.lastContentKey?.availableWidth == 320)
        #expect(webView.configuration.userContentController.userScripts.count == 1)

        // Subpixel jitter around 320 quantizes to 320 and does not reload.
        webView.frame = CGRect(x: 0, y: 0, width: 320.4, height: 120)
        webView.setNeedsLayout()
        webView.layoutIfNeeded()
        #expect(coordinator.documentLoadCount == 1)
        #expect(coordinator.lastObservedWidth == 320)
    }

    @Test
    func coordinatorResizesWithoutReloadingAndCachesPerCurrentQuantizedWidth() {
        var measuredHeight: CGFloat = 0
        let html = "<p>resize-\(UUID().uuidString)</p>"
        let parent = HTMLWebView(
            html: html,
            height: Binding(
                get: { measuredHeight },
                set: { measuredHeight = $0 }
            )
        )
        let coordinator = parent.makeCoordinator()
        let webView = LayoutObservingHTMLWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 120),
            configuration: HTMLWebSecurityConfiguration.make()
        )
        coordinator.webView = webView
        webView.onWidthChange = { [weak coordinator] width in
            coordinator?.handleLayoutWidthChange(width)
        }

        let documentKey = HTMLWebDocumentKey(
            measurementVersion: 7,
            html: html,
            fontName: "System",
            sizeMultiplier: 1,
            useSystemDynamicType: true,
            dynamicTypeSize: .large,
            suppressLongPressInteractions: false
        )
        let input = HTMLWebView.Coordinator.RenderInput(
            documentKey: documentKey,
            fontSize: 17,
            cssFontFamily: "-apple-system"
        )

        coordinator.syncRender(input: input, in: webView)
        #expect(coordinator.documentLoadCount == 1)
        let keyAt320 = documentKey.contentKey(availableWidth: 320)
        let keyAt480 = documentKey.contentKey(availableWidth: 480)

        #expect(coordinator.processHeightMessageBody(["generation": 1, "width": 320, "height": 210]))
        #expect(measuredHeight == 210)
        #expect(HTMLHeightCache.shared.height(for: keyAt320) == 210)

        webView.frame = CGRect(x: 0, y: 0, width: 480, height: 120)
        webView.setNeedsLayout()
        webView.layoutIfNeeded()

        #expect(coordinator.documentLoadCount == 1)
        #expect(coordinator.lastObservedWidth == 480)
        #expect(coordinator.lastContentKey == keyAt480)

        #expect(coordinator.processHeightMessageBody(["generation": 1, "width": 480, "height": 145]))
        #expect(measuredHeight == 145)
        #expect(HTMLHeightCache.shared.height(for: keyAt480) == 145)
        #expect(HTMLHeightCache.shared.height(for: keyAt320) == 210)
    }

    @Test
    func coordinatorAppliesCachedHeightImmediatelyWhenResizingBackToPreviouslyMeasuredWidth() async {
        var measuredHeight: CGFloat = 0
        let html = "<p>resize-cache-hit-\(UUID().uuidString)</p>"
        let parent = HTMLWebView(
            html: html,
            height: Binding(
                get: { measuredHeight },
                set: { measuredHeight = $0 }
            )
        )
        let coordinator = parent.makeCoordinator()
        let webView = LayoutObservingHTMLWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 120),
            configuration: HTMLWebSecurityConfiguration.make()
        )
        coordinator.webView = webView
        webView.onWidthChange = { [weak coordinator] width in
            coordinator?.handleLayoutWidthChange(width)
        }

        let documentKey = HTMLWebDocumentKey(
            measurementVersion: 7,
            html: html,
            fontName: "System",
            sizeMultiplier: 1,
            useSystemDynamicType: true,
            dynamicTypeSize: .large,
            suppressLongPressInteractions: false
        )
        let keyAt480 = documentKey.contentKey(availableWidth: 480)
        HTMLHeightCache.shared.setHeight(132, for: keyAt480)

        coordinator.syncRender(
            input: HTMLWebView.Coordinator.RenderInput(
                documentKey: documentKey,
                fontSize: 17,
                cssFontFamily: "-apple-system"
            ),
            in: webView
        )
        #expect(coordinator.documentLoadCount == 1)

        webView.frame = CGRect(x: 0, y: 0, width: 480, height: 120)
        webView.setNeedsLayout()
        webView.layoutIfNeeded()

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                continuation.resume()
            }
        }

        #expect(coordinator.documentLoadCount == 1)
        #expect(measuredHeight == 132)
    }

    @Test
    func applyMeasuredHeightSkipsCachingWhenWebViewWidthIsZero() {
        var measuredHeight: CGFloat = 0
        let html = "<p>zero-width-\(UUID().uuidString)</p>"
        let parent = HTMLWebView(
            html: html,
            height: Binding(
                get: { measuredHeight },
                set: { measuredHeight = $0 }
            )
        )
        let coordinator = parent.makeCoordinator()
        let zeroWidthWebView = LayoutObservingHTMLWebView(
            frame: .zero,
            configuration: HTMLWebSecurityConfiguration.make()
        )
        coordinator.webView = zeroWidthWebView

        let zeroKey = HTMLContentKey(
            measurementVersion: 7,
            html: html,
            fontName: "System",
            sizeMultiplier: 1,
            useSystemDynamicType: true,
            dynamicTypeSize: .large,
            availableWidth: 0
        )
        let token = coordinator.beginRender(for: zeroKey)

        #expect(coordinator.applyMeasuredHeight(180, for: token))
        #expect(HTMLHeightCache.shared.height(for: zeroKey) == nil)
    }

    @Test
    func coordinatorBlocksDisallowedURLsInNormalizationAndRouting() throws {
        let preference = HTMLTestInAppBrowserPreference()
        defer { preference.restore() }
        let systemOpener = HTMLTestRecordingSystemURLOpener()
        let router = systemOpener.makeRouter()
        router.useInAppBrowser = true
        var measuredHeight: CGFloat = 0
        let parent = HTMLWebView(
            html: "<p>security</p>",
            height: Binding(
                get: { measuredHeight },
                set: { measuredHeight = $0 }
            ),
            externalURLRouter: router
        )
        let coordinator = parent.makeCoordinator()

        #expect(coordinator.normalizedURL(from: "shortcuts://run-shortcut?name=pwn") == nil)
        #expect(coordinator.normalizedURL(from: "hackerspub://post/123") == nil)
        #expect(coordinator.normalizedURL(from: "javascript:alert(1)") == nil)
        #expect(coordinator.normalizedURL(from: "https://example.com/post") == URL(string: "https://example.com/post"))

        let disallowedURL = try #require(URL(string: "shortcuts://run-shortcut?name=pwn"))
        coordinator.route(url: disallowedURL)
        #expect(router.destination == nil)
        #expect(systemOpener.openedURLs.isEmpty)

        let allowedURL = try #require(URL(string: "https://example.com/post"))
        coordinator.route(url: allowedURL)
        #expect(router.destination?.url == allowedURL)
        #expect(systemOpener.openedURLs.isEmpty)
    }

    @Test
    func coordinatorRejectsHeightMessageMeasuredBeforeWidthOnlyResize() {
        var measuredHeight: CGFloat = 0
        let html = "<p>stale-width-\(UUID().uuidString)</p>"
        let parent = HTMLWebView(
            html: html,
            height: Binding(
                get: { measuredHeight },
                set: { measuredHeight = $0 }
            )
        )
        let coordinator = parent.makeCoordinator()
        let webView = LayoutObservingHTMLWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 120),
            configuration: HTMLWebSecurityConfiguration.make()
        )
        coordinator.webView = webView
        webView.onWidthChange = { [weak coordinator] width in
            coordinator?.handleLayoutWidthChange(width)
        }

        let documentKey = HTMLWebDocumentKey(
            measurementVersion: 7,
            html: html,
            fontName: "System",
            sizeMultiplier: 1,
            useSystemDynamicType: true,
            dynamicTypeSize: .large,
            suppressLongPressInteractions: false
        )
        coordinator.syncRender(
            input: HTMLWebView.Coordinator.RenderInput(
                documentKey: documentKey,
                fontSize: 17,
                cssFontFamily: "-apple-system"
            ),
            in: webView
        )
        let keyAt480 = documentKey.contentKey(availableWidth: 480)

        webView.frame = CGRect(x: 0, y: 0, width: 480, height: 120)
        webView.setNeedsLayout()
        webView.layoutIfNeeded()
        #expect(coordinator.documentLoadCount == 1)
        #expect(coordinator.lastContentKey == keyAt480)

        // Same generation, but measured at the old 320pt layout width.
        #expect(!coordinator.processHeightMessageBody(["generation": 1, "width": 320, "height": 999]))
        #expect(measuredHeight != 999)
        #expect(HTMLHeightCache.shared.height(for: keyAt480) == nil)

        // Messages without a measured width cannot be validated and are ignored.
        #expect(!coordinator.processHeightMessageBody(["generation": 1, "height": 998]))
        #expect(measuredHeight != 998)

        // Sub-point rounding of the current width is accepted.
        #expect(coordinator.processHeightMessageBody(["generation": 1, "width": 480.4, "height": 160]))
        #expect(measuredHeight == 160)
        #expect(HTMLHeightCache.shared.height(for: keyAt480) == 160)
    }

    @Test
    func measurementScriptReportsTheMeasuredLayoutWidth() {
        let source = HTMLWebViewScriptBuilder.source(
            suppressLongPressInteractions: false,
            pressToTapThresholdMs: 450,
            renderGeneration: 9
        )

        #expect(source.contains("width: measuredLayoutWidth()"))
        #expect(source.contains("function measuredLayoutWidth()"))
    }

    /// R6: a fractional resize from 320 to 320 2/3 keeps the render generation
    /// but moves the cache key from the 320 bucket to the 321 bucket, so a
    /// height measured at 320 must not be applied or cached under 321.
    @Test
    func coordinatorRejectsHeightMeasuredInAnotherWidthBucketAfterFractionalResize() {
        var measuredHeight: CGFloat = 0
        let html = "<p>fractional-width-\(UUID().uuidString)</p>"
        let parent = HTMLWebView(
            html: html,
            height: Binding(
                get: { measuredHeight },
                set: { measuredHeight = $0 }
            )
        )
        let coordinator = parent.makeCoordinator()
        let webView = LayoutObservingHTMLWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 120),
            configuration: HTMLWebSecurityConfiguration.make()
        )
        coordinator.webView = webView
        webView.onWidthChange = { [weak coordinator] width in
            coordinator?.handleLayoutWidthChange(width)
        }
        let documentKey = HTMLWebDocumentKey(
            measurementVersion: 7,
            html: html,
            fontName: "System",
            sizeMultiplier: 1,
            useSystemDynamicType: true,
            dynamicTypeSize: .large,
            suppressLongPressInteractions: false
        )
        coordinator.syncRender(
            input: HTMLWebView.Coordinator.RenderInput(
                documentKey: documentKey,
                fontSize: 17,
                cssFontFamily: "-apple-system"
            ),
            in: webView
        )
        let keyAt320 = documentKey.contentKey(availableWidth: 320)
        let keyAt321 = documentKey.contentKey(availableWidth: 321)
        #expect(coordinator.processHeightMessageBody(["generation": 1, "width": 320, "height": 210]))
        #expect(HTMLHeightCache.shared.height(for: keyAt320) == 210)

        let fractionalWidth: CGFloat = 320 + 2.0 / 3.0
        webView.frame = CGRect(x: 0, y: 0, width: fractionalWidth, height: 120)
        webView.setNeedsLayout()
        webView.layoutIfNeeded()
        #expect(coordinator.documentLoadCount == 1)
        #expect(coordinator.lastContentKey == keyAt321)

        // Less than one point from the new width, but measured in the 320 bucket.
        #expect(!coordinator.processHeightMessageBody(["generation": 1, "width": 320, "height": 999]))
        #expect(measuredHeight != 999)
        #expect(HTMLHeightCache.shared.height(for: keyAt321) == nil)
        #expect(HTMLHeightCache.shared.height(for: keyAt320) == 210)

        // WebKit lays out in 1/64 CSS px, so the same fractional width may arrive
        // slightly rounded; it stays in the 321 bucket and is accepted.
        #expect(coordinator.processHeightMessageBody(["generation": 1, "width": 320.65625, "height": 260]))
        #expect(measuredHeight == 260)
        #expect(HTMLHeightCache.shared.height(for: keyAt321) == 260)
    }

    @Test
    func measuredWidthMatchesOnlyWithinTheSameQuantizedBucket() {
        func matches(_ measured: CGFloat, _ current: CGFloat) -> Bool {
            HTMLWebView.Coordinator.isMeasuredWidth(measured, currentFor: current)
        }
        let oneThird: CGFloat = 320 + 1.0 / 3.0
        let twoThirds: CGFloat = 320 + 2.0 / 3.0
        // Fractional widths inside one bucket are tolerated in both directions.
        #expect(matches(320.328125, oneThird))
        #expect(matches(320.4, 320))
        #expect(matches(321, twoThirds))
        // Crossing the rounding boundary changes the cache key, so it is rejected
        // even when the widths differ by less than one point.
        let crossesUp = matches(320, twoThirds)
        let crossesAtHalf = matches(320.49, 320.5)
        let zeroWidth = matches(0, 320)
        let nanWidth = matches(.nan, 320)
        #expect(crossesUp == false)
        #expect(crossesAtHalf == false)
        #expect(zeroWidth == false)
        #expect(nanWidth == false)
    }
}
