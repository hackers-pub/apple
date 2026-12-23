import SwiftUI

/// Asks what to do with writing that an earlier editor could not finish. There is no third answer:
/// the text stays on the device until one is given.
struct ComposeRecoveryOfferAlert: ViewModifier {
    let isOffered: Bool
    let restore: () -> Void
    let discard: () -> Void

    func body(content: Content) -> some View {
        content.alert(
            NSLocalizedString("recovery.offer.title", comment: "Unsaved text from an interrupted editor was found"),
            isPresented: .constant(isOffered)
        ) {
            // Without a button in this role the system adds its own Cancel, which would answer nothing.
            Button(
                NSLocalizedString("recovery.offer.restore", comment: "Restore unsaved text"),
                role: .cancel,
                action: restore
            )
            Button(
                NSLocalizedString("recovery.offer.discard", comment: "Delete unsaved text"),
                role: .destructive,
                action: discard
            )
        } message: {
            Text(NSLocalizedString("recovery.offer.message", comment: "Explains the unsaved text"))
        }
    }
}
