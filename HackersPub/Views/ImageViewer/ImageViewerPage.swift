import Kingfisher
import SwiftUI

/// One image of the full-screen viewer: loading, failed with Retry, or zoomable.
struct ImageViewerPage: View {
    private enum Phase {
        case loading
        case loaded(UIImage)
        case failed
    }

    /// Larger images are decoded at this size, which stays sharp when zoomed and
    /// needs at most 64 MB.
    static let maximumPixelLength: CGFloat = 4096

    let item: MediaItem
    let isCurrent: Bool
    let onDrag: (ImageViewerDrag) -> Void

    @State private var phase = Phase.loading
    @State private var attempt = 0

    var body: some View {
        Group {
            switch phase {
            case .loading:
                ProgressView()
                    .tint(.white)
            case let .loaded(image):
                ZoomableImageView(
                    image: image,
                    accessibilityText: accessibilityText,
                    isCurrent: isCurrent,
                    onDrag: onDrag
                )
            case .failed:
                VStack(spacing: 12) {
                    Label(
                        NSLocalizedString("error.loadFailed.title", comment: "Load failure title"),
                        systemImage: "exclamationmark.triangle"
                    )
                    Button(NSLocalizedString("common.retry", comment: "Retry button")) {
                        phase = .loading
                        attempt += 1
                    }
                    .buttonStyle(.bordered)
                }
                .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: attempt) {
            await load()
        }
    }

    private var accessibilityText: String {
        item.alt?.nilIfBlank ?? NSLocalizedString("image.action.alertTitle", comment: "Image accessibility label")
    }

    private func load() async {
        if case .loaded = phase { return }
        guard let url = URL(string: item.url) else {
            phase = .failed
            return
        }
        do {
            phase = .loaded(try await Self.image(from: url))
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed
        }
    }

    static func image(from url: URL) async throws -> UIImage {
        let size = CGSize(width: maximumPixelLength, height: maximumPixelLength)
        return try await KingfisherManager.shared.retrieveImage(
            with: url,
            options: [.processor(DownsamplingImageProcessor(size: size)), .scaleFactor(1), .cacheOriginalImage]
        ).image
    }
}
