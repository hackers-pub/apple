import SwiftUI

struct PostActionConfirmations: ViewModifier {
    let kind: PostKind
    let hasShared: Bool
    @Binding var isConfirmingShare: Bool
    @Binding var isConfirmingDeletion: Bool
    let share: () -> Void
    let delete: () -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                hasShared ? kind.undoRepostQuestion : kind.repostQuestion,
                isPresented: $isConfirmingShare,
                titleVisibility: .visible
            ) {
                Button(hasShared ? PostL10n.undoRepostAction : PostL10n.repostAction, action: share)
                Button(PostL10n.cancel, role: .cancel) {}
            }
            .confirmationDialog(
                kind.deleteQuestion,
                isPresented: $isConfirmingDeletion,
                titleVisibility: .visible
            ) {
                Button(
                    NSLocalizedString("delete.confirm.action", comment: "Delete confirmation action"),
                    role: .destructive,
                    action: delete
                )
                Button(PostL10n.cancel, role: .cancel) {}
            }
    }
}
