// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) import ApolloAPI

public extension HackersPub {
  /// The processing status of an individual report.  Reports are grouped into cases; a report's status follows its case's status when the case is resolved.
  nonisolated enum FlagStatus: String, EnumType {
    /// Dismissed; the report was judged not a violation.
    case dismissed = "DISMISSED"
    /// Received and awaiting moderator review.
    case pending = "PENDING"
    /// Processing complete; a moderation action was taken.
    case resolved = "RESOLVED"
    /// A moderator is reviewing the case.
    case reviewing = "REVIEWING"
  }

}