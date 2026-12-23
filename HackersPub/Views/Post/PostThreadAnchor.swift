import SwiftUI

/// The items of a detail screen that its scroll view keeps in place.
enum PostThreadItem: Hashable {
    case ancestor(String)
    /// The parent, the post itself and its replies.
    case post(String)
}

/// Keeps the reader's place when posts appear, grow or shrink above it.
///
/// `scrollPosition(id:)` does this in lazy stacks only. A lazy stack would drop the
/// post's web view, and what the reader revealed or chose, whenever they scroll up.
/// SwiftUI reports most changes only after a frame with them was shown, so this moves
/// the scroll view itself, in the layout pass that moved the posts.
@MainActor
final class PostThreadAnchor {
    private let markers = NSHashTable<PostThreadMarkerView>.weakObjects()
    private weak var scrollView: UIScrollView?
    private var observations: [NSKeyValueObservation] = []
    /// Marks the item at the top of the screen, whose place is kept.
    private weak var held: PostThreadMarkerView?
    /// How far below the first visible line the held item starts.
    private var distance: CGFloat = 0
    /// The height of the content when `distance` was last right.
    private var contentHeight: CGFloat = 0
    private var isCorrecting = false

    fileprivate func add(_ marker: PostThreadMarkerView) {
        markers.add(marker)
        if case .post = marker.item {
            // Another post came on screen.
            held = nil
        }
        guard let scrollView = marker.enclosingContentScrollView, scrollView !== self.scrollView else { return }
        self.scrollView = scrollView
        observations = [
            scrollView.observe(\.contentSize) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.requestLayout() }
            },
            scrollView.observe(\.contentOffset) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.scrollViewMoved() }
            }
        ]
    }

    /// The posts have their new places only at the end of the running layout pass.
    private func requestLayout() {
        (held ?? markers.anyObject)?.setNeedsLayout()
    }

    private func scrollViewMoved() {
        guard let scrollView, !isCorrecting else { return }
        if scrollView.contentSize.height == contentHeight {
            holdTopItem()
        } else {
            // Not the reader: the scroll view moves by itself when its content gets too short.
            requestLayout()
        }
    }

    private func holdTopItem() {
        guard let scrollView else { return }
        contentHeight = scrollView.contentSize.height
        let line = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
        let items = markers.allObjects.filter { $0.window != nil }.map { (marker: $0, top: $0.top(in: scrollView)) }
        // An item at the top can be a point lower, or slightly more after rounding.
        let above = items.filter { $0.top <= line + 1.5 }.max { $0.top < $1.top }
        guard let item = above ?? items.min(by: { $0.top < $1.top }) else { return }
        held = item.marker
        distance = item.top - line
    }

    fileprivate func keepPlace() {
        guard let scrollView else { return }
        guard let held, held.window != nil else {
            holdTopItem()
            return
        }
        contentHeight = scrollView.contentSize.height
        let inset = scrollView.adjustedContentInset
        let current = scrollView.contentOffset.y
        // The reader may be pulling beyond the edges.
        let highest = min(current, -inset.top)
        let lowest = max(current, contentHeight + inset.bottom - scrollView.bounds.height, -inset.top)
        let offset = min(max(held.top(in: scrollView) - distance - inset.top, highest), lowest)
        guard abs(offset - current) > 0.1 else { return }
        isCorrecting = true
        scrollView.contentOffset.y = offset
        isCorrecting = false
    }
}

extension View {
    /// Marks a direct item of the thread, whose place can be kept.
    func threadItem(_ item: PostThreadItem, anchor: PostThreadAnchor) -> some View {
        background { PostThreadMarker(item: item, anchor: anchor) }
    }
}

private struct PostThreadMarker: UIViewRepresentable {
    let item: PostThreadItem
    let anchor: PostThreadAnchor

    func makeUIView(context _: Context) -> PostThreadMarkerView {
        PostThreadMarkerView(item: item, anchor: anchor)
    }

    func updateUIView(_ marker: PostThreadMarkerView, context _: Context) {
        marker.item = item
    }
}

/// Lies behind an item, so that its place can be read during layout.
final class PostThreadMarkerView: UIView {
    private let anchor: PostThreadAnchor

    var item: PostThreadItem {
        didSet {
            if item != oldValue, window != nil {
                anchor.add(self)
            }
        }
    }

    init(item: PostThreadItem, anchor: PostThreadAnchor) {
        self.item = item
        self.anchor = anchor
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            anchor.add(self)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        anchor.keepPlace()
    }

    func top(in scrollView: UIScrollView) -> CGFloat {
        convert(bounds.origin, to: scrollView).y
    }
}
