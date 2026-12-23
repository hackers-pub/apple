import SwiftUI

enum HTMLContentRenderMode {
    case richWebView
    case lightweightText
}

enum HTMLContentRenderingContext {
    case feedPreview
    case embeddedPreview
    case detail
    case document
    case profileBio
}

struct MediaItem: Identifiable {
    let id: String
    let url: String
    let thumbnailUrl: String?
    let alt: String?
    let width: Int?
    let height: Int?
    /// Hidden behind a warning until the reader asks for it.
    let isSensitive: Bool
    let kind: PostMediaKind

    init(
        id: String? = nil,
        url: String,
        thumbnailUrl: String?,
        alt: String?,
        width: Int?,
        height: Int?,
        isSensitive: Bool = false,
        kind: PostMediaKind = .image
    ) {
        self.url = url
        self.thumbnailUrl = thumbnailUrl
        self.alt = alt
        self.width = width
        self.height = height
        self.isSensitive = isSensitive
        self.kind = kind
        self.id = id ?? url
    }
}

extension MediaItem {
    /// Returns one unique ID per input position. The first occurrence of every
    /// original ID keeps it, and every original ID is reserved before any
    /// suffix is allocated, so a duplicate can never take an ID (such as
    /// `photo#2`) that a later item already owns.
    static func uniqueIDs(for ids: [String]) -> [String] {
        var reservedIDs = Set(ids)
        var claimedOriginalIDs = Set<String>()
        claimedOriginalIDs.reserveCapacity(ids.count)
        var nextSuffix: [String: Int] = [:]

        return ids.map { id in
            if claimedOriginalIDs.insert(id).inserted {
                return id
            }

            var suffix = nextSuffix[id] ?? 2
            var candidate = "\(id)#\(suffix)"
            while reservedIDs.contains(candidate) {
                suffix += 1
                candidate = "\(id)#\(suffix)"
            }
            reservedIDs.insert(candidate)
            nextSuffix[id] = suffix + 1
            return candidate
        }
    }

    static func disambiguatedItems(_ items: [MediaItem]) -> [MediaItem] {
        zip(items, uniqueIDs(for: items.map(\.id))).map { item, uniqueID in
            guard uniqueID != item.id else { return item }
            return MediaItem(
                id: uniqueID,
                url: item.url,
                thumbnailUrl: item.thumbnailUrl,
                alt: item.alt,
                width: item.width,
                height: item.height,
                isSensitive: item.isSensitive,
                kind: item.kind
            )
        }
    }
}

struct HTMLContentView: View {
    let html: String
    let media: [MediaItem]
    var renderMode: HTMLContentRenderMode = .richWebView
    var renderingContext: HTMLContentRenderingContext = .document
    var onTap: (() -> Void)?
    var suppressLongPressInteractions: Bool = false
    var sneakPeekPostId: String?
    var sneakPeekActorHandle: String?
    var sneakPeekShareURL: URL?
    var readMoreText: String? = nil
    /// Headings that a surrounding `ScrollViewReader` can scroll to by ID.
    var anchorIDs: Set<String> = []
    /// Tells whether the headings are in place yet.
    var onAnchorsPlaced: ((Bool) -> Void)?
    @State private var anchors: [HTMLWebAnchor] = []
    @State private var richContentState = HTMLContentReloadState()
    @State private var lightweightTextHeight: CGFloat = 0
    @State private var mediaContainerWidth: CGFloat = 0
    @State private var isVisible: Bool = false
    @Environment(AuthManager.self) private var authManager
    @Environment(NavigationCoordinator.self) private var navigationCoordinator
    @Environment(ExternalURLRouter.self) private var externalURLRouter
    @Environment(\.displayScale) private var displayScale

    /// Holds a place for text that is still being prepared: about 40 characters
    /// per line, 20 points per line, 200 points at most.
    static func estimatedHeight(for html: String) -> CGFloat {
        min(max(2, CGFloat(html.utf16.count) / 40) * 20, 200)
    }

    private var estimatedMinHeight: CGFloat {
        Self.estimatedHeight(for: html)
    }

    private func richHeightBinding(for html: String) -> Binding<CGFloat> {
        Binding(
            get: { richContentState.height(for: html) },
            set: { measuredHeight in
                richContentState.applyMeasuredHeight(measuredHeight, for: html)
            }
        )
    }

    var body: some View {
        let plan = renderPlan

        VStack(alignment: .leading, spacing: 8) {
            if plan.rendererKind == .richWebView {
                // Display text content with smooth transition
                ZStack(alignment: .topLeading) {
                    let richContentHeight = richContentState.height(for: html)
                    let isRichContentLoading = richContentState.isLoading(for: html)

                    // Placeholder skeleton while loading
                    if isRichContentLoading, richContentHeight == 0 {
                        VStack(alignment: .leading, spacing: 8) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.gray.opacity(0.2))
                                .frame(height: 16)
                                .frame(maxWidth: .infinity)

                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.gray.opacity(0.2))
                                .frame(height: 16)
                                .frame(maxWidth: .infinity)

                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.gray.opacity(0.2))
                                .frame(height: 16)
                                .frame(maxWidth: 200)
                        }
                        .frame(minHeight: estimatedMinHeight)
                        .redacted(reason: .placeholder)
                        .shimmering()
                    }

                    // Only mount the web view once the cell has scrolled into view
                    if isVisible {
                        HTMLWebView(
                            html: html,
                            height: richHeightBinding(for: html),
                            authManager: authManager,
                            navigationCoordinator: navigationCoordinator,
                            externalURLRouter: externalURLRouter,
                            suppressLongPressInteractions: suppressLongPressInteractions,
                            onAnchorsChange: anchorIDs.isEmpty ? nil : { measured in
                                anchors = measured.filter { anchorIDs.contains($0.id) }
                            }
                        )
                        .id(plan.contentIdentity)
                        .frame(height: richContentHeight > 0 ? richContentHeight : estimatedMinHeight)
                        .background(alignment: .top) {
                            HTMLAnchorLadder(anchors: anchors)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .opacity(richContentHeight > 0 ? 1 : 0)
                    }
                }
                .id(plan.contentIdentity)
                // Gate heavy web-view creation on actual visibility
                .onAppear {
                    richContentState.beginRendering(html: html)
                    isVisible = true
                }
                .onChange(of: html) { _, newHTML in
                    richContentState.beginRendering(html: newHTML)
                    anchors = []
                }
                .onChange(of: anchors.isEmpty) { _, isEmpty in
                    // A new heading can be scrolled to only after this update.
                    Task { onAnchorsPlaced?(!isEmpty) }
                }
            } else if plan.rendererKind == .interactiveText {
                Group {
                    if plan.allowsTextSelection {
                        SelectableHTMLTextView(
                            html: html,
                            height: $lightweightTextHeight,
                            font: .body,
                            color: .primary,
                            authManager: authManager,
                            navigationCoordinator: navigationCoordinator,
                            externalURLRouter: externalURLRouter,
                            readMoreText: readMoreText
                        )
                    } else {
                        InteractiveHTMLTextView(
                            html: html,
                            height: $lightweightTextHeight,
                            font: .body,
                            color: .primary,
                            onTap: onTap,
                            authManager: authManager,
                            navigationCoordinator: navigationCoordinator,
                            externalURLRouter: externalURLRouter,
                            sneakPeekPostId: sneakPeekPostId,
                            sneakPeekActorHandle: sneakPeekActorHandle,
                            sneakPeekShareURL: sneakPeekShareURL,
                            readMoreText: readMoreText
                        )
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: lightweightTextHeight > 0 ? lightweightTextHeight : nil)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
                .padding(.bottom, 2)
                .onChange(of: html) { _, _ in
                    lightweightTextHeight = 0
                }
            } else {
                HTMLTextView(html: html, readMoreText: readMoreText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
                    .padding(.bottom, 2)
            }

            if !plan.media.isEmpty {
                HTMLMediaCarousel(
                    media: plan.media,
                    height: plan.carouselHeight,
                    containerWidth: $mediaContainerWidth
                )
            }
        }
    }
}

private extension HTMLContentView {
    var renderPlan: HTMLContentRenderPlan {
        HTMLContentRenderPlan.make(
            .init(
                html: html,
                media: media,
                renderMode: renderMode,
                renderingContext: renderingContext,
                hasTapHandler: onTap != nil,
                sneakPeekPostId: sneakPeekPostId,
                sneakPeekShareURL: sneakPeekShareURL,
                mediaContainerWidth: mediaContainerWidth,
                displayScale: displayScale
            )
        )
    }
}

struct PostContentPreviewView: View {
    let html: String
    let media: [MediaItem]
    var onTap: (() -> Void)?
    var suppressLongPressInteractions: Bool = false
    var sneakPeekPostId: String?
    var sneakPeekActorHandle: String?
    var sneakPeekShareURL: URL?
    var readMoreText: String? = nil

    var body: some View {
        HTMLContentView(
            html: html,
            media: media,
            renderMode: .lightweightText,
            renderingContext: .feedPreview,
            onTap: onTap,
            suppressLongPressInteractions: suppressLongPressInteractions,
            sneakPeekPostId: sneakPeekPostId,
            sneakPeekActorHandle: sneakPeekActorHandle,
            sneakPeekShareURL: sneakPeekShareURL,
            readMoreText: readMoreText
        )
    }
}

struct EmbeddedPostContentPreviewView: View {
    let html: String
    let media: [MediaItem]
    var onTap: (() -> Void)?
    var suppressLongPressInteractions: Bool = false
    var sneakPeekPostId: String?
    var sneakPeekActorHandle: String?
    var sneakPeekShareURL: URL?
    var readMoreText: String? = nil

    var body: some View {
        HTMLContentView(
            html: html,
            media: media,
            renderMode: .lightweightText,
            renderingContext: .embeddedPreview,
            onTap: onTap,
            suppressLongPressInteractions: suppressLongPressInteractions,
            sneakPeekPostId: sneakPeekPostId,
            sneakPeekActorHandle: sneakPeekActorHandle,
            sneakPeekShareURL: sneakPeekShareURL,
            readMoreText: readMoreText
        )
    }
}

struct PostContentDetailView: View {
    let html: String
    let media: [MediaItem]

    var body: some View {
        HTMLContentView(
            html: html,
            media: media,
            renderingContext: .detail
        )
    }
}

struct ArticleContentDocumentView: View {
    let html: String
    let media: [MediaItem]
    var anchorIDs: Set<String> = []
    var onAnchorsPlaced: ((Bool) -> Void)?

    var body: some View {
        HTMLContentView(
            html: html,
            media: media,
            renderingContext: .document,
            anchorIDs: anchorIDs,
            onAnchorsPlaced: onAnchorsPlaced
        )
    }
}

struct ProfileBioContentView: View {
    let html: String

    var body: some View {
        HTMLContentView(
            html: html,
            media: [],
            renderMode: .lightweightText,
            renderingContext: .profileBio
        )
    }
}

/// Shimmer effect for skeleton loading
extension View {
    func shimmering() -> some View {
        modifier(ShimmerModifier())
    }
}

struct ShimmerModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    LinearGradient(
                        colors: [.clear, Color.white.opacity(0.3), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .offset(x: phase)
                    .mask { content }
                    .onAppear {
                        withAnimation(.linear(duration: 1.0).repeatForever(autoreverses: false)) {
                            phase = 400
                        }
                    }
                }
            }
    }
}
