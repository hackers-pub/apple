// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) import ApolloAPI

public extension HackersPub {
  /// Controls how much post content may be included in push notification payloads. Payloads can be displayed on a lock screen and pass through third-party push services.
  nonisolated enum PushNotificationPreviewPolicy: String, EnumType {
    /// Include a short preview whenever the notification has post content, including restricted or sensitive posts.
    case all = "ALL"
    /// Never include post content previews in push notification payloads.
    case none = "NONE"
    /// Include a short preview only for non-sensitive `PUBLIC` or `UNLISTED` posts. Other notifications use generic copy.
    case publicOnly = "PUBLIC_ONLY"
  }

}