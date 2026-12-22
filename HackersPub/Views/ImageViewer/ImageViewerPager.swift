import SwiftUI

/// Pages through pictures on the whole screen. A `TabView` cannot reach below the navigation bar: it moves its
/// pages down and no longer turns them.
struct ImageViewerPager: View {
    let media: [MediaItem]
    @Binding var currentIndex: Int
    let onDrag: (ImageViewerDrag) -> Void

    private var position: Binding<Int?> {
        Binding(get: { currentIndex }, set: { currentIndex = $0 ?? currentIndex })
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(media.enumerated(), id: \.offset) { index, item in
                    ImageViewerPage(item: item, isCurrent: index == currentIndex, onDrag: onDrag)
                        .containerRelativeFrame([.horizontal, .vertical])
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: position)
        .scrollIndicators(.hidden)
        .ignoresSafeArea()
        .overlay(alignment: .bottom) {
            if media.count > 1 {
                ImageViewerPageControl(count: media.count, currentIndex: $currentIndex)
            }
        }
    }
}

private struct ImageViewerPageControl: UIViewRepresentable {
    let count: Int
    @Binding var currentIndex: Int

    func makeUIView(context: Context) -> UIPageControl {
        let control = UIPageControl()
        control.backgroundStyle = .prominent
        control.addTarget(context.coordinator, action: #selector(Coordinator.changePage), for: .valueChanged)
        return control
    }

    func updateUIView(_ control: UIPageControl, context: Context) {
        context.coordinator.parent = self
        control.numberOfPages = count
        control.currentPage = currentIndex
    }

    func sizeThatFits(_: ProposedViewSize, uiView control: UIPageControl, context _: Context) -> CGSize? {
        control.size(forNumberOfPages: count)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: ImageViewerPageControl

        init(parent: ImageViewerPageControl) {
            self.parent = parent
        }

        @objc
        func changePage(_ control: UIPageControl) {
            withAnimation {
                parent.currentIndex = control.currentPage
            }
        }
    }
}
