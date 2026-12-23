import Foundation

/// An unsent note as it is kept on the device.
struct ComposeRecoveryContent: Codable, Equatable, Sendable {
    struct Photo: Codable, Equatable, Sendable {
        let id: UUID
        let alt: String
        let needsAltReview: Bool
        let mediumID: String?
        let mediumNodeID: String?
    }

    let content: String
    /// Only what the author picked. Anything else follows the account again after restoring.
    let language: String?
    let visibility: String?
    let quotePolicy: String?
    let isDeliveryUnconfirmed: Bool
    let photos: [Photo]
}
