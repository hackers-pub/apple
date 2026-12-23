import Foundation

/// Whose unsaved writing the editors keep. Nothing else about the account is needed for that.
@MainActor
enum RecoveryAccount {
    static var currentID: String? {
        // Known at launch without a network, and nil as soon as the session ends.
        AuthManager.shared.accountIdentity?.id
    }
}
