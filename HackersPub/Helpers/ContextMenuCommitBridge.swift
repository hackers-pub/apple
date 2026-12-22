import SwiftUI
import UIKit

enum ContextMenuWidthResolver {
    static func resolve(
        proposedWidth: CGFloat?,
        localWidth: CGFloat,
        parentWidth: CGFloat?,
        windowWidth: CGFloat?
    ) -> CGFloat {
        [proposedWidth, localWidth, parentWidth, windowWidth]
            .compactMap { $0 }
            .first { $0.isFinite && $0 > 0 }
            ?? 1
    }
}

/// Size of the full-screen previews that context menus show for posts and profiles.
enum SneakPeekPreviewLayout {
    static let height: CGFloat = 560
    private static let widthRange: ClosedRange<CGFloat> = 280 ... 380
    private static let horizontalMargin: CGFloat = 24

    static func width(inContainerOfWidth containerWidth: CGFloat?) -> CGFloat {
        guard let containerWidth else { return widthRange.upperBound }
        return min(widthRange.upperBound, max(widthRange.lowerBound, containerWidth - horizontalMargin))
    }
}

struct ContextMenuContainer<Content: View>: UIViewControllerRepresentable {
    let content: Content
    let makeConfiguration: (_ windowSize: CGSize?) -> UIContextMenuConfiguration?
    let onCommit: (() -> Void)?
    /// Reading it makes a new text size update this view, and so measure it again.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func makeUIViewController(context _: Context) -> HostingController<Content> {
        HostingController(
            rootView: content,
            makeConfiguration: makeConfiguration,
            onCommit: onCommit
        )
    }

    func updateUIViewController(_ uiViewController: HostingController<Content>, context _: Context) {
        uiViewController.update(
            rootView: content,
            makeConfiguration: makeConfiguration,
            onCommit: onCommit,
            dynamicTypeSize: dynamicTypeSize
        )
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiViewController: HostingController<Content>,
        context _: Context
    ) -> CGSize? {
        uiViewController.preferredSize(for: proposal)
    }
}

final class HostingController<Content: View>: UIViewController, UIContextMenuInteractionDelegate {
    private let hostingController: UIHostingController<Content>
    private var makeConfiguration: (_ windowSize: CGSize?) -> UIContextMenuConfiguration?
    private var onCommit: (() -> Void)?
    private var dynamicTypeSize: DynamicTypeSize?

    init(
        rootView: Content,
        makeConfiguration: @escaping (_ windowSize: CGSize?) -> UIContextMenuConfiguration?,
        onCommit: (() -> Void)?
    ) {
        hostingController = UIHostingController(rootView: rootView)
        self.makeConfiguration = makeConfiguration
        self.onCommit = onCommit
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = .clear
        view.clipsToBounds = true

        addChild(hostingController)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.backgroundColor = .clear
        view.addSubview(hostingController.view)
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.topAnchor.constraint(equalTo: view.topAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        hostingController.didMove(toParent: self)
        hostingController.sizingOptions = [.intrinsicContentSize, .preferredContentSize]

        view.addInteraction(UIContextMenuInteraction(delegate: self))
    }

    func update(
        rootView: Content,
        makeConfiguration: @escaping (_ windowSize: CGSize?) -> UIContextMenuConfiguration?,
        onCommit: (() -> Void)?,
        dynamicTypeSize: DynamicTypeSize
    ) {
        hostingController.rootView = rootView
        self.makeConfiguration = makeConfiguration
        self.onCommit = onCommit
        if self.dynamicTypeSize != dynamicTypeSize {
            self.dynamicTypeSize = dynamicTypeSize
            view.invalidateIntrinsicContentSize()
        }
    }

    /// The content also grows and shrinks by itself: a name is rendered again some
    /// time after the text size changed. The SwiftUI view around this controller
    /// keeps the old height unless it is told.
    override func preferredContentSizeDidChange(forChildContentContainer container: any UIContentContainer) {
        super.preferredContentSizeDidChange(forChildContentContainer: container)
        view.invalidateIntrinsicContentSize()
    }

    func preferredSize(for proposal: ProposedViewSize) -> CGSize {
        let targetWidth = ContextMenuWidthResolver.resolve(
            proposedWidth: proposal.width,
            localWidth: view.bounds.width,
            parentWidth: view.superview?.bounds.width ?? parent?.view.bounds.width,
            windowWidth: view.window?.bounds.width
        )
        let targetSize = CGSize(
            width: targetWidth,
            height: proposal.height ?? CGFloat.greatestFiniteMagnitude
        )
        return hostingController.sizeThatFits(in: targetSize)
    }

    func contextMenuInteraction(
        _: UIContextMenuInteraction,
        configurationForMenuAtLocation _: CGPoint
    ) -> UIContextMenuConfiguration? {
        makeConfiguration(view.window?.bounds.size)
    }

    func contextMenuInteraction(
        _: UIContextMenuInteraction,
        willPerformPreviewActionForMenuWith _: UIContextMenuConfiguration,
        animator: UIContextMenuInteractionCommitAnimating
    ) {
        guard let onCommit else { return }
        animator.addCompletion {
            DispatchQueue.main.async {
                onCommit()
            }
        }
    }
}

extension View {
    func uiContextMenu(
        makeConfiguration: @escaping (_ windowSize: CGSize?) -> UIContextMenuConfiguration?,
        onCommit: (() -> Void)? = nil
    ) -> some View {
        ContextMenuContainer(
            content: self,
            makeConfiguration: makeConfiguration,
            onCommit: onCommit
        )
    }
}
