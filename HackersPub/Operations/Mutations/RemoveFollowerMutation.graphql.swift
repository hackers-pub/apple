// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct RemoveFollowerMutation: GraphQLMutation {
    public static let operationName: String = "RemoveFollowerMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation RemoveFollowerMutation($actorId: ID!) { removeFollower(input: { actorId: $actorId }) { __typename ... on RemoveFollowerPayload { followee { __typename id } follower { __typename ...RelationshipFields } } ... on InvalidInputError { inputPath } ... on NotAuthenticatedError { notAuthenticated } } }"#,
        fragments: [RelationshipFields.self]
      ))

    public var actorId: ID

    public init(actorId: ID) {
      self.actorId = actorId
    }

    @_spi(Unsafe) public var __variables: Variables? { ["actorId": actorId] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("removeFollower", RemoveFollower.self, arguments: ["input": ["actorId": .variable("actorId")]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        RemoveFollowerMutation.Data.self
      ] }

      /// Remove an `Actor` from the selected viewer account's followers. This deletes the follower relationship without blocking the actor; remote followers receive an ActivityPub `Reject` for the original `Follow`.
      public var removeFollower: RemoveFollower { __data["removeFollower"] }

      /// RemoveFollower
      ///
      /// Parent Type: `RemoveFollowerResult`
      nonisolated public struct RemoveFollower: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.RemoveFollowerResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsRemoveFollowerPayload.self),
          .inlineFragment(AsInvalidInputError.self),
          .inlineFragment(AsNotAuthenticatedError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          RemoveFollowerMutation.Data.RemoveFollower.self
        ] }

        public var asRemoveFollowerPayload: AsRemoveFollowerPayload? { _asInlineFragment() }
        public var asInvalidInputError: AsInvalidInputError? { _asInlineFragment() }
        public var asNotAuthenticatedError: AsNotAuthenticatedError? { _asInlineFragment() }

        /// RemoveFollower.AsRemoveFollowerPayload
        ///
        /// Parent Type: `RemoveFollowerPayload`
        nonisolated public struct AsRemoveFollowerPayload: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = RemoveFollowerMutation.Data.RemoveFollower
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.RemoveFollowerPayload }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("followee", Followee.self),
            .field("follower", Follower.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            RemoveFollowerMutation.Data.RemoveFollower.self,
            RemoveFollowerMutation.Data.RemoveFollower.AsRemoveFollowerPayload.self
          ] }

          /// The selected viewer account's `Actor` whose follower list changed.
          public var followee: Followee { __data["followee"] }
          /// The removed follower `Actor`. The actor may follow the viewer again later unless separately blocked.
          public var follower: Follower { __data["follower"] }

          /// RemoveFollower.AsRemoveFollowerPayload.Followee
          ///
          /// Parent Type: `Actor`
          nonisolated public struct Followee: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("id", HackersPub.ID.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              RemoveFollowerMutation.Data.RemoveFollower.AsRemoveFollowerPayload.Followee.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
          }

          /// RemoveFollower.AsRemoveFollowerPayload.Follower
          ///
          /// Parent Type: `Actor`
          nonisolated public struct Follower: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .fragment(RelationshipFields.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              RemoveFollowerMutation.Data.RemoveFollower.AsRemoveFollowerPayload.Follower.self,
              RelationshipFields.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
            /// Follow state from the selected viewer account to this actor. Pending remote follows return `PENDING` until an `Accept` or `Reject` arrives. Unauthenticated requests and the selected viewer actor themselves return `NONE`. Pass `actingAccountId` for an organization perspective.
            public var viewerFollowState: GraphQLEnum<HackersPub.ViewerFollowState> { __data["viewerFollowState"] }
            /// True if the selected viewer account has an accepted follow for this actor. Pending follow requests return `false`; use `viewerFollowState` to distinguish `PENDING` from `NONE`. Always false for unauthenticated requests or when the actor is the selected viewer actor themselves. Pass `actingAccountId` for an organization perspective.
            public var viewerFollows: Bool { __data["viewerFollows"] }
            /// True if this actor follows the selected viewer account. Always false for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
            public var followsViewer: Bool { __data["followsViewer"] }
            /// True if the selected viewer account has blocked this actor. Always false for unauthenticated requests. Pass `actingAccountId` for an organization perspective.
            public var viewerBlocks: Bool { __data["viewerBlocks"] }

            public struct Fragments: FragmentContainer {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              public var relationshipFields: RelationshipFields { _toFragment() }
            }
          }
        }

        /// RemoveFollower.AsInvalidInputError
        ///
        /// Parent Type: `InvalidInputError`
        nonisolated public struct AsInvalidInputError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = RemoveFollowerMutation.Data.RemoveFollower
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.InvalidInputError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("inputPath", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            RemoveFollowerMutation.Data.RemoveFollower.self,
            RemoveFollowerMutation.Data.RemoveFollower.AsInvalidInputError.self
          ] }

          public var inputPath: String { __data["inputPath"] }
        }

        /// RemoveFollower.AsNotAuthenticatedError
        ///
        /// Parent Type: `NotAuthenticatedError`
        nonisolated public struct AsNotAuthenticatedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = RemoveFollowerMutation.Data.RemoveFollower
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthenticatedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthenticated", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            RemoveFollowerMutation.Data.RemoveFollower.self,
            RemoveFollowerMutation.Data.RemoveFollower.AsNotAuthenticatedError.self
          ] }

          public var notAuthenticated: String { __data["notAuthenticated"] }
        }
      }
    }
  }

}