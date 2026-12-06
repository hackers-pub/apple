// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct ViewerQuery: GraphQLQuery {
    public static let operationName: String = "ViewerQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query ViewerQuery { viewer { __typename id uuid emails { __typename email primary verified } username name bio avatarMediumId avatarUrl handle links { __typename id name url } } }"#
      ))

    public init() {}

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Query }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("viewer", Viewer?.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        ViewerQuery.Data.self
      ] }

      /// The `Account` of the currently authenticated user, or `null` when not authenticated. Use this as the entry point for all viewer-specific data (notifications, drafts, settings).
      public var viewer: Viewer? { __data["viewer"] }

      /// Viewer
      ///
      /// Parent Type: `Account`
      nonisolated public struct Viewer: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Account }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", HackersPub.ID.self),
          .field("uuid", HackersPub.UUID.self),
          .field("emails", [Email]?.self),
          .field("username", String.self),
          .field("name", String.self),
          .field("bio", HackersPub.Markdown.self),
          .field("avatarMediumId", HackersPub.UUID?.self),
          .field("avatarUrl", HackersPub.URL.self),
          .field("handle", String.self),
          .field("links", [Link].self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          ViewerQuery.Data.Viewer.self
        ] }

        public var id: HackersPub.ID { __data["id"] }
        public var uuid: HackersPub.UUID { __data["uuid"] }
        /// Private email credentials, visible only to this authenticated personal account's owner; `null` for other viewers and organizations. New registrations are limited to five verified addresses; existing legacy addresses remain visible.
        public var emails: [Email]? { __data["emails"] }
        public var username: String { __data["username"] }
        /// The account holder's display name.  Empty when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator (mirrors the redacted `Actor`).
        public var name: String { __data["name"] }
        /// The account holder's profile bio in Markdown.  Empty when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator.
        public var bio: HackersPub.Markdown { __data["bio"] }
        /// UUID of the medium used as this account's avatar.  `null` when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator, so the real avatar medium cannot be resolved through `node(id:)`.
        public var avatarMediumId: HackersPub.UUID? { __data["avatarMediumId"] }
        @available(*, deprecated, message: "Use avatarMediumId instead.")
        public var avatarUrl: HackersPub.URL { __data["avatarUrl"] }
        /// Full fediverse handle including the instance host, e.g., @alice@hackers.pub. Suitable for display and for cross-instance @-mention targeting.
        public var handle: String { __data["handle"] }
        /// Profile links displayed on the account's public page, ordered by their display index. Links with a non-null `verified` timestamp have passed rel-me verification.  Empty when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator, mirroring the suspended ActivityPub actor stub.
        public var links: [Link] { __data["links"] }

        /// Viewer.Email
        ///
        /// Parent Type: `AccountEmail`
        nonisolated public struct Email: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.AccountEmail }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("email", String.self),
            .field("primary", Bool.self),
            .field("verified", HackersPub.DateTime?.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ViewerQuery.Data.Viewer.Email.self
          ] }

          /// The stored address, preserving its original spelling. Visible only to its account owner.
          public var email: String { __data["email"] }
          /// Whether ordinary notification digests are sent here. The primary address must be verified.
          public var primary: Bool { __data["primary"] }
          /// When ownership was confirmed; `null` for a legacy address awaiting verification.
          public var verified: HackersPub.DateTime? { __data["verified"] }
        }

        /// Viewer.Link
        ///
        /// Parent Type: `AccountLink`
        nonisolated public struct Link: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.AccountLink }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("id", HackersPub.ID.self),
            .field("name", String.self),
            .field("url", HackersPub.URL.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ViewerQuery.Data.Viewer.Link.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          public var name: String { __data["name"] }
          public var url: HackersPub.URL { __data["url"] }
        }
      }
    }
  }

}