// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Objects {
  /// Notification that the original of an article this account is credited with translating has changed, so the affected translations need review. Repeated source edits coalesce into this one row per article: `sourceRevision` always names the newest published revision and `languages` is recomputed, so a language reviewed in between drops out. Reading it is not approval: the translation stays in `NEEDS_REVIEW` until someone publishes or acknowledges it.
  nonisolated static let ArticleTranslationSourceChangedNotification = ApolloAPI.Object(
    typename: "ArticleTranslationSourceChangedNotification",
    implementedInterfaces: [
      HackersPub.Interfaces.Node.self,
      HackersPub.Interfaces.Notification.self
    ],
    keyFields: nil
  )
}