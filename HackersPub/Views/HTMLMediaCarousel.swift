import SwiftUI
import UIKit

/// A post's attachments, one per page. Sensitive ones stay hidden, and are not
/// downloaded, until the reader asks for them.
struct HTMLMediaCarousel: View {
    private struct Selection: Identifiable {
        let id: String
        let items: [MediaItem]
        let index: Int
    }

    let media: [HTMLContentMediaRenderPlan]
    let height: CGFloat
    /// Measured here, and used by the caller to plan the height.
    @Binding var containerWidth: CGFloat

    @State private var selection: Selection?
    @State private var actionMessage: String?
    @State private var isSavingImage = false
    @ScaledMetric private var warningHeight: CGFloat = 96
    @Environment(\.displayScale) private var displayScale
    @Environment(ExternalURLRouter.self) private var externalURLRouter
    @Environment(SceneState.self) private var scene: SceneState?

    var body: some View {
        TabView {
            if containerWidth > 0 {
                ForEach(media) { plan in
                    SensitiveContentGate(
                        isSensitive: plan.item.isSensitive,
                        summary: nil,
                        kind: .media,
                        contentID: plan.id
                    ) {
                        page(plan)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ZStack {
                    Color.gray.opacity(0.1)
                    ProgressView()
                }
            }
        }
        .tabViewStyle(.page)
        .frame(height: height + (media.contains(where: \.item.isSensitive) ? warningHeight : 0))
        .clipShape(.rect(cornerRadius: 12))
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width in
            if width > 0 {
                containerWidth = width
            }
        }
        .fullScreenCover(item: $selection) { selection in
            FullScreenImageView(
                mediaItem: selection.items[selection.index],
                allMedia: selection.items,
                initialIndex: selection.index
            )
        }
        .alert(
            NSLocalizedString("image.action.alertTitle", comment: "Image action result title"),
            isPresented: Binding(
                get: { actionMessage != nil },
                set: { isPresented in
                    if !isPresented {
                        actionMessage = nil
                    }
                }
            )
        ) {
            Button(NSLocalizedString("compose.error.ok", comment: "OK button"), role: .cancel) {
                actionMessage = nil
            }
        } message: {
            Text(actionMessage ?? "")
        }
    }

    /// The images the viewer pages through after `selected` was opened: other
    /// sensitive images are left out, because the reader has not chosen them here.
    static func viewerItems(
        opening selected: HTMLContentMediaRenderPlan,
        in media: [HTMLContentMediaRenderPlan]
    ) -> (items: [MediaItem], index: Int) {
        let shown = media.filter { plan in
            plan.item.kind == .image && (plan.id == selected.id || !plan.item.isSensitive)
        }
        return (shown.map(\.item), shown.firstIndex { $0.id == selected.id } ?? 0)
    }

    @ViewBuilder
    private func page(_ plan: HTMLContentMediaRenderPlan) -> some View {
        if plan.item.kind == .image {
            HTMLRetryableRemoteImage(
                url: plan.sourceURL,
                alternativeText: plan.item.alt,
                downsamplingSize: plan.downsamplingSize,
                cancelsOnDisappear: plan.cancelsOnDisappear
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
            .onTapGesture {
                open(plan)
            }
            .accessibilityAddTraits(.isButton)
            .uiContextMenu(
                makeConfiguration: { windowSize in
                    makeContextMenuConfiguration(for: plan.item, windowSize: windowSize)
                },
                onCommit: {
                    open(plan)
                }
            )
        } else {
            HTMLMediaFileTile(item: plan.item) { url in
                externalURLRouter.open(url)
            }
        }
    }

    private func open(_ plan: HTMLContentMediaRenderPlan) {
        let (items, index) = Self.viewerItems(opening: plan, in: media)
        guard items.indices.contains(index) else { return }
        selection = Selection(id: plan.id, items: items, index: index)
    }

    private func previewSize(for item: MediaItem, windowSize: CGSize?) -> CGSize {
        guard let width = item.width,
              let height = item.height,
              width > 0,
              height > 0
        else {
            return CGSize(width: 320, height: 420)
        }

        let maxWidth = windowSize.map { min($0.width - 48, 380) } ?? 380
        let maxHeight = windowSize.map { min($0.height - 220, 560) } ?? 560
        let scale = min(maxWidth / CGFloat(width), maxHeight / CGFloat(height))

        return CGSize(
            width: CGFloat(width) * scale,
            height: CGFloat(height) * scale
        )
    }

    private func makeContextMenuConfiguration(for item: MediaItem, windowSize: CGSize?) -> UIContextMenuConfiguration {
        UIContextMenuConfiguration(
            identifier: nil,
            previewProvider: {
                let size = previewSize(for: item, windowSize: windowSize)
                let preview = ImageSneakPeekPreview(
                    item: item,
                    pixelSize: CGSize(width: size.width * displayScale, height: size.height * displayScale)
                )
                .frame(width: size.width, height: size.height)
                let controller = UIHostingController(rootView: preview)
                controller.view.backgroundColor = .systemBackground
                controller.preferredContentSize = size
                return controller
            },
            actionProvider: { _ in
                makeContextMenu(for: item)
            }
        )
    }

    private func makeContextMenu(for item: MediaItem) -> UIMenu {
        var elements: [UIMenuElement] = [
            UIAction(
                title: isSavingImage
                    ? NSLocalizedString("image.action.downloading", comment: "Downloading image")
                    : NSLocalizedString("image.action.download", comment: "Download image"),
                image: UIImage(systemName: "arrow.down.circle"),
                attributes: isSavingImage ? .disabled : []
            ) { _ in
                saveImage(item)
            }
        ]
        if let url = URL(string: item.url) {
            elements.append(
                UIAction(
                    title: NSLocalizedString("image.action.share", comment: "Share image"),
                    image: UIImage(systemName: "square.and.arrow.up")
                ) { _ in
                    presentShareSheet(items: [url])
                }
            )
        }
        return UIMenu(children: elements)
    }

    private func saveImage(_ item: MediaItem) {
        guard !isSavingImage else { return }
        isSavingImage = true

        Task {
            defer { isSavingImage = false }
            actionMessage = await ImageDownloadService.saveMessage(for: item.url)
        }
    }

    private func presentShareSheet(items: [Any]) {
        Task {
            if let error = await ShareSheetPresentationCaller.shared.present(items: items, in: scene?.window) {
                actionMessage = error.userFacingMessage
            }
        }
    }
}

/// A video or other file, which the system player or browser opens.
struct HTMLMediaFileTile: View {
    let item: MediaItem
    let onOpen: (URL) -> Void

    /// The address to open, unless it is unsafe.
    static func openableURL(of item: MediaItem) -> URL? {
        URL(string: item.url).flatMap { HTMLContentLink.isOpenable($0) ? $0 : nil }
    }

    var body: some View {
        let url = Self.openableURL(of: item)
        Button {
            if let url {
                onOpen(url)
            }
        } label: {
            VStack(spacing: 8) {
                Label(title, systemImage: item.kind == .video ? "play.rectangle" : "paperclip")
                    .font(.headline)
                if let alt = item.alt?.nilIfBlank {
                    Text(alt)
                        .font(.footnote)
                        .lineLimit(3)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.gray.opacity(0.1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(url == nil)
    }

    private var title: String {
        item.kind == .video
            ? NSLocalizedString("media.action.openVideo", comment: "Open a video")
            : NSLocalizedString("media.action.openFile", comment: "Open an attachment")
    }
}

private struct ImageSneakPeekPreview: View {
    let item: MediaItem
    let pixelSize: CGSize

    var body: some View {
        ZStack {
            Color.black

            HTMLRetryableRemoteImage(
                url: URL(string: item.url),
                alternativeText: item.alt,
                downsamplingSize: pixelSize,
                cancelsOnDisappear: true,
                failureBackground: .black,
                failureForeground: .white
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .clipShape(.rect(cornerRadius: 16))
    }
}
