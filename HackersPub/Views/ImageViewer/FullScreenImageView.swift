import SwiftUI

struct FullScreenImageView: View {
    private struct Description: Identifiable {
        let id: Int
        let text: String
    }

    let mediaItem: MediaItem
    let allMedia: [MediaItem]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var currentIndex: Int
    @State private var dragOffset: CGFloat = 0
    @State private var height: CGFloat = 0
    @State private var actionMessage: String?
    @State private var isSavingImage = false
    @State private var presentedDescription: Description?

    init(
        mediaItem: MediaItem,
        allMedia: [MediaItem],
        initialIndex: Int? = nil
    ) {
        self.mediaItem = mediaItem
        self.allMedia = allMedia
        let index = HTMLMediaPager.resolvedInitialIndex(
            preferredIndex: initialIndex,
            for: mediaItem,
            in: allMedia
        )
        _currentIndex = State(initialValue: index)
    }

    private var currentMedia: MediaItem {
        HTMLMediaPager.currentMedia(
            fallback: mediaItem,
            allMedia: allMedia,
            index: currentIndex
        )
    }

    /// Also refuses production URLs while a debug build runs against a local server.
    private var shareableURL: URL? {
        URL(string: currentMedia.url).flatMap { HTMLWebNavigationPolicy.isAllowedUserURL($0) ? $0 : nil }
    }

    var body: some View {
        NavigationStack {
            ImageViewerPager(
                media: allMedia.isEmpty ? [mediaItem] : allMedia,
                currentIndex: $currentIndex,
                onDrag: handleDrag
            )
            .offset(y: dragOffset)
            .background {
                Color.black
                    .opacity(ImageViewerDrag.backgroundOpacity(translation: dragOffset, height: height))
                    .ignoresSafeArea()
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
            }
            .containerBackground(.clear, for: .navigation)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbarVisibility(dragOffset == 0 ? .visible : .hidden, for: .navigationBar)
        }
        // Shows the post behind the picture while it is dragged away.
        .presentationBackground(.clear)
        .accessibilityAction(.escape) { dismiss() }
        .sheet(item: $presentedDescription) { description in
            ImageDescriptionSheet(text: description.text)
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

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(NSLocalizedString("common.close", comment: "Close"), systemImage: "xmark") {
                dismiss()
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if let text = currentMedia.alt?.nilIfBlank {
                Button {
                    presentedDescription = Description(id: currentIndex, text: text)
                } label: {
                    Text(verbatim: "ALT")
                }
                .accessibilityLabel(NSLocalizedString("image.action.description", comment: "Image description"))
            }

            Button(
                NSLocalizedString("image.action.download", comment: "Download image"),
                systemImage: isSavingImage ? "arrow.down.circle.dotted" : "arrow.down",
                action: saveCurrentImage
            )
            .disabled(isSavingImage)

            if let shareableURL {
                ShareLink(item: shareableURL) {
                    Label(
                        NSLocalizedString("image.action.share", comment: "Share image"),
                        systemImage: "square.and.arrow.up"
                    )
                }
            }
        }
    }

    private func handleDrag(_ drag: ImageViewerDrag) {
        switch drag {
        case let .moved(translation):
            dragOffset = translation
        case let .ended(translation, velocity):
            if ImageViewerDrag.closes(translation: translation, velocity: velocity, height: height) {
                close(towardsTop: translation < 0)
            } else {
                withAnimation(reduceMotion ? nil : .snappy) {
                    dragOffset = 0
                }
            }
        }
    }

    private func close(towardsTop: Bool) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            dragOffset = towardsTop ? -height : height
        } completion: {
            // The picture has already left the screen.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                dismiss()
            }
        }
    }

    private func saveCurrentImage() {
        guard !isSavingImage else { return }
        isSavingImage = true

        Task {
            defer { isSavingImage = false }
            actionMessage = await ImageDownloadService.saveMessage(for: currentMedia.url)
        }
    }
}

private struct ImageDescriptionSheet: View {
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .navigationTitle(NSLocalizedString("image.action.description", comment: "Image description"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(NSLocalizedString("common.done", comment: "Done")) {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
