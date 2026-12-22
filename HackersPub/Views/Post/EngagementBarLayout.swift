import SwiftUI

/// Puts as many actions in a row as fit and the others in the More menu.
struct EngagementBarLayout: View {
    let actions: [EngagementAction]
    let menu: PostMenuContent
    let showsZeroCounts: Bool
    var loading: Set<EngagementAction.Kind> = []
    var isDeleting = false
    let perform: (EngagementAction.Kind, EngagementGesture) -> Void
    let run: (PostMoreMenu.Command) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(0 ..< max(actions.count, 1), id: \.self) { hiddenCount in
                row(visible: actions.dropLast(hiddenCount), overflow: actions.suffix(hiddenCount))
            }
        }
        .foregroundStyle(.secondary)
    }

    private func row(visible: ArraySlice<EngagementAction>, overflow: ArraySlice<EngagementAction>) -> some View {
        HStack(spacing: 8) {
            ForEach(visible.filter { $0.kind != .bookmark }, content: button)

            Spacer(minLength: 0)

            ForEach(visible.filter { $0.kind == .bookmark }, content: button)

            if !overflow.isEmpty || !menu.isEmpty {
                PostMoreMenu(
                    content: menu,
                    overflow: Array(overflow),
                    isDeleting: isDeleting,
                    perform: perform,
                    run: run
                )
            }
        }
    }

    private func button(_ action: EngagementAction) -> some View {
        EngagementToolbarButton(
            action: action,
            showsZeroCount: showsZeroCounts,
            isLoading: loading.contains(action.kind),
            perform: { perform(action.kind, $0) }
        )
    }
}
