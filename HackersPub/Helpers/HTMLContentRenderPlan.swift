import CoreGraphics
import Foundation

enum HTMLContentRendererKind: Equatable {
    case richWebView
    case interactiveText
    case staticText
}

struct HTMLContentMediaRenderPlan: Identifiable {
    let id: String
    let item: MediaItem
    let sourceURL: URL?
    let downsamplingSize: CGSize
    let cancelsOnDisappear: Bool
}

struct HTMLContentRenderPlan {
    struct Input {
        let html: String
        let media: [MediaItem]
        let renderMode: HTMLContentRenderMode
        let renderingContext: HTMLContentRenderingContext
        let hasTapHandler: Bool
        let sneakPeekPostId: String?
        let sneakPeekShareURL: URL?
        let mediaContainerWidth: CGFloat
        let displayScale: CGFloat
    }

    let rendererKind: HTMLContentRendererKind
    let allowsTextSelection: Bool
    let contentIdentity: String
    let carouselHeight: CGFloat
    let media: [HTMLContentMediaRenderPlan]

    @MainActor
    static func make(_ input: Input) -> Self {
        let rendererKind = rendererKind(for: input)
        let carouselHeight = HTMLMediaLayout.carouselHeight(
            containerWidth: input.mediaContainerWidth,
            media: input.media
        )
        let downsamplingSize = HTMLMediaLayout.downsamplingSize(
            containerWidth: input.mediaContainerWidth,
            carouselHeight: carouselHeight,
            displayScale: input.displayScale
        )

        let uniqueIDs = MediaItem.uniqueIDs(for: input.media.map(\.id))
        let mediaPlans = zip(input.media, uniqueIDs).map { item, uniqueID in
            HTMLContentMediaRenderPlan(
                id: uniqueID,
                item: item,
                sourceURL: item.thumbnailUrl.flatMap(URL.init(string:)) ?? URL(string: item.url),
                downsamplingSize: downsamplingSize,
                cancelsOnDisappear: true
            )
        }

        return Self(
            rendererKind: rendererKind,
            allowsTextSelection: rendererKind == .interactiveText &&
                HTMLTextInteractionPolicy.allowsSelection(in: input.renderingContext),
            contentIdentity: input.sneakPeekPostId ?? input.html,
            carouselHeight: carouselHeight,
            media: mediaPlans
        )
    }

    private static func rendererKind(for input: Input) -> HTMLContentRendererKind {
        switch input.renderingContext {
        case .feedPreview, .embeddedPreview:
            let hasInteractiveBehavior = input.hasTapHandler ||
                input.sneakPeekPostId != nil ||
                input.sneakPeekShareURL != nil ||
                containsAnchorHTML(input.html)
            return hasInteractiveBehavior ? .interactiveText : .staticText
        case .profileBio:
            return .interactiveText
        case .detail, .document:
            return input.renderMode == .richWebView ? .richWebView : .interactiveText
        }
    }

    static func containsAnchorHTML(_ html: String) -> Bool {
        let utf8 = html.utf8
        var index = utf8.startIndex

        while index < utf8.endIndex {
            let byte = utf8[index]
            if byte == HTMLASCII.lessThan {
                let afterLT = utf8.index(after: index)
                if afterLT < utf8.endIndex, utf8[afterLT].lowercasedASCII == 0x61 { // 'a'
                    let afterA = utf8.index(after: afterLT)
                    if afterA < utf8.endIndex, utf8[afterA].isHTMLWhitespace {
                        return true
                    }
                }
            } else if byte.lowercasedASCII == 0x68, // 'h'
                      HTMLUTF8Scanner.hasPrefix("href", in: utf8, at: index, caseInsensitive: true)
            {
                var probe = utf8.index(index, offsetBy: 4)
                while probe < utf8.endIndex, utf8[probe].isHTMLWhitespace {
                    probe = utf8.index(after: probe)
                }
                if probe < utf8.endIndex, utf8[probe] == HTMLASCII.equals {
                    return true
                }
            }
            index = utf8.index(after: index)
        }

        return false
    }
}
