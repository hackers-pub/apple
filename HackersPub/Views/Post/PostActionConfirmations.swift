import SwiftUI

struct PostActionConfirmations: ViewModifier {
    let hasShared: Bool
    @Binding var isConfirmingShare: Bool
    @Binding var isConfirmingDeletion: Bool
    let share: () -> Void
    let delete: () -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                hasShared
                    ? NSLocalizedString("share.confirm.unshareTitle", comment: "Title for undoing a share")
                    : NSLocalizedString("share.confirm.shareTitle", comment: "Title for sharing a post"),
                isPresented: $isConfirmingShare,
                titleVisibility: .visible
            ) {
                Button(
                    hasShared
                        ? PostL10n.unshareAction
                        : NSLocalizedString("share.confirm.shareAction", comment: "Confirms sharing"),
                    action: share
                )
                Button(PostL10n.cancel, role: .cancel) {}
            }
            .confirmationDialog(
                NSLocalizedString("delete.confirm.title", comment: "Delete confirmation title"),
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
