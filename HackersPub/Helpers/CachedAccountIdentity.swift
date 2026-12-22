import Foundation

/// The signed-in account, stored so that the app can show it before the network
/// answers. It holds no credential.
struct CachedAccountIdentity: Codable, Equatable, Sendable {
    let id: String
    let uuid: String
    let username: String
    let handle: String
    let avatarURL: URL?
}
