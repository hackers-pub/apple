// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

public extension HackersPub.Objects {
  /// Notification that this account received invitation slots. A direct grant names the moderator in `actors`; an automatic or bulk distribution has no actor and is system-authored.
  nonisolated static let InvitationGrantedNotification = ApolloAPI.Object(
    typename: "InvitationGrantedNotification",
    implementedInterfaces: [
      HackersPub.Interfaces.Node.self,
      HackersPub.Interfaces.Notification.self
    ],
    keyFields: nil
  )
}