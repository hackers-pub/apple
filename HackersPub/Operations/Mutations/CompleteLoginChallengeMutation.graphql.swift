// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct CompleteLoginChallengeMutation: GraphQLMutation {
    public static let operationName: String = "CompleteLoginChallengeMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation CompleteLoginChallengeMutation($token: UUID!, $code: String!) { completeLoginChallenge(token: $token, code: $code) { __typename ... on Session { id account { __typename id username name actor { __typename ...ActorFields } handle } } ... on AccountBannedError { since } } }"#,
        fragments: [ActorFields.self]
      ))

    public var token: UUID
    public var code: String

    public init(
      token: UUID,
      code: String
    ) {
      self.token = token
      self.code = code
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "token": token,
      "code": code
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("completeLoginChallenge", CompleteLoginChallenge?.self, arguments: [
          "token": .variable("token"),
          "code": .variable("code")
        ]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        CompleteLoginChallengeMutation.Data.self
      ] }

      /// Exchange the `(token, code)` pair from a magic link email for a session. Returns `null` when the challenge does not exist or the code does not match, email sign-in is disabled, or email credentials were revoked, and `AccountBannedError` when the credential is valid but the account is permanently suspended (banned). The returned `Session.id` is the bearer token to include in the `Authorization` header for subsequent authenticated requests.
      public var completeLoginChallenge: CompleteLoginChallenge? { __data["completeLoginChallenge"] }

      /// CompleteLoginChallenge
      ///
      /// Parent Type: `CompleteLoginChallengeResult`
      nonisolated public struct CompleteLoginChallenge: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.CompleteLoginChallengeResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsSession.self),
          .inlineFragment(AsAccountBannedError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          CompleteLoginChallengeMutation.Data.CompleteLoginChallenge.self
        ] }

        public var asSession: AsSession? { _asInlineFragment() }
        public var asAccountBannedError: AsAccountBannedError? { _asInlineFragment() }

        /// CompleteLoginChallenge.AsSession
        ///
        /// Parent Type: `Session`
        nonisolated public struct AsSession: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = CompleteLoginChallengeMutation.Data.CompleteLoginChallenge
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Session }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("id", HackersPub.UUID.self),
            .field("account", Account.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            CompleteLoginChallengeMutation.Data.CompleteLoginChallenge.self,
            CompleteLoginChallengeMutation.Data.CompleteLoginChallenge.AsSession.self
          ] }

          /// The access token for the session.
          public var id: HackersPub.UUID { __data["id"] }
          public var account: Account { __data["account"] }

          /// CompleteLoginChallenge.AsSession.Account
          ///
          /// Parent Type: `Account`
          nonisolated public struct Account: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Account }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("id", HackersPub.ID.self),
              .field("username", String.self),
              .field("name", String.self),
              .field("actor", Actor.self),
              .field("handle", String.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              CompleteLoginChallengeMutation.Data.CompleteLoginChallenge.AsSession.Account.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
            public var username: String { __data["username"] }
            /// The account holder's display name.  Empty when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator (mirrors the redacted `Actor`).
            public var name: String { __data["name"] }
            /// The public ActivityPub identity for this account. All public data — name, bio, posts, followers — lives on the `Actor`. Use this to access fields that are visible to everyone.
            public var actor: Actor { __data["actor"] }
            /// Full fediverse handle including the instance host, e.g., @alice@hackers.pub. Suitable for display and for cross-instance @-mention targeting.
            public var handle: String { __data["handle"] }

            /// CompleteLoginChallenge.AsSession.Account.Actor
            ///
            /// Parent Type: `Actor`
            nonisolated public struct Actor: HackersPub.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .fragment(ActorFields.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                CompleteLoginChallengeMutation.Data.CompleteLoginChallenge.AsSession.Account.Actor.self,
                ActorFields.self
              ] }

              public var id: HackersPub.ID { __data["id"] }
              /// The actor's display name rendered as HTML, with custom emoji shortcodes replaced by inline `<img>` elements. `null` when the actor has no display name set, or is permanently suspended (banned) and the viewer is neither the actor nor a moderator.
              public var name: HackersPub.HTML? { __data["name"] }
              /// The actor's display name as a plain string, before custom emoji shortcodes are replaced with `<img>` tags. Use `name` instead when rendering to HTML.  `null` when the actor has no display name, or is permanently suspended (banned) and the viewer is neither the actor nor a moderator.
              public var rawName: String? { __data["rawName"] }
              /// Full fediverse handle in `@username@host` format, ready to use in @-mentions across the fediverse.
              public var handle: String { __data["handle"] }
              /// URL of the actor's avatar image. Falls back to a Gravatar URL derived from the account's email for local actors without an uploaded avatar.  Replaced with the anonymous placeholder avatar when the actor is permanently suspended (banned) and the viewer is neither the actor nor a moderator.
              public var avatarUrl: HackersPub.URL { __data["avatarUrl"] }

              public struct Fragments: FragmentContainer {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public var actorFields: ActorFields { _toFragment() }
              }
            }
          }
        }

        /// CompleteLoginChallenge.AsAccountBannedError
        ///
        /// Parent Type: `AccountBannedError`
        nonisolated public struct AsAccountBannedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = CompleteLoginChallengeMutation.Data.CompleteLoginChallenge
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.AccountBannedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("since", HackersPub.DateTime.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            CompleteLoginChallengeMutation.Data.CompleteLoginChallenge.self,
            CompleteLoginChallengeMutation.Data.CompleteLoginChallenge.AsAccountBannedError.self
          ] }

          /// When the permanent suspension took effect (the banned actor's `suspended` timestamp).
          public var since: HackersPub.DateTime { __data["since"] }
        }
      }
    }
  }

}