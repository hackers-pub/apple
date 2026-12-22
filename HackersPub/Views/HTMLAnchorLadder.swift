import SwiftUI

/// Where a heading starts, measured from the top of its web view.
struct HTMLWebAnchor: Equatable {
    let id: String
    let top: CGFloat
}

/// Invisible views placed over the headings of a web view, so that a
/// `ScrollViewReader` can scroll to them.
struct HTMLAnchorLadder: View {
    struct Step: Identifiable, Equatable {
        let id: String
        let height: CGFloat
    }

    let anchors: [HTMLWebAnchor]

    var body: some View {
        let layout = Self.layout(anchors)
        VStack(spacing: 0) {
            Color.clear.frame(height: layout.leadingHeight)
            ForEach(layout.steps) { step in
                Color.clear
                    .frame(height: step.height)
                    .id(step.id)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Each step reaches down to the next heading. When headings share an ID,
    /// the first one wins, as it does in a browser.
    static func layout(_ anchors: [HTMLWebAnchor]) -> (leadingHeight: CGFloat, steps: [Step]) {
        var seen = Set<String>()
        let ordered = anchors
            .filter { $0.top.isFinite && seen.insert($0.id).inserted }
            .map { HTMLWebAnchor(id: $0.id, top: max(0, $0.top)) }
            .sorted { $0.top < $1.top }
        let steps = ordered.indices.map { index in
            let nextTop = index + 1 < ordered.count ? ordered[index + 1].top : ordered[index].top + 1
            return Step(id: ordered[index].id, height: nextTop - ordered[index].top)
        }
        return (ordered.first?.top ?? 0, steps)
    }
}
