// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct FollowActorMutation: GraphQLMutation {
    public static let operationName: String = "FollowActorMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation FollowActorMutation($actorId: ID!) { followActor(input: { actorId: $actorId }) { __typename ... on FollowActorPayload { followee { __typename ...RelationshipFields } follower { __typename id } } ... on InvalidInputError { inputPath } ... on NotAuthenticatedError { notAuthenticated } ... on ActorSuspendedError { suspendedUntil } ... on OrganizationPermissionError { message } } }"#,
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
        .field("followActor", FollowActor.self, arguments: ["input": ["actorId": .variable("actorId")]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        FollowActorMutation.Data.self
      ] }

      public var followActor: FollowActor { __data["followActor"] }

      /// FollowActor
      ///
      /// Parent Type: `FollowActorResult`
      nonisolated public struct FollowActor: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.FollowActorResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsFollowActorPayload.self),
          .inlineFragment(AsInvalidInputError.self),
          .inlineFragment(AsNotAuthenticatedError.self),
          .inlineFragment(AsActorSuspendedError.self),
          .inlineFragment(AsOrganizationPermissionError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          FollowActorMutation.Data.FollowActor.self
        ] }

        public var asFollowActorPayload: AsFollowActorPayload? { _asInlineFragment() }
        public var asInvalidInputError: AsInvalidInputError? { _asInlineFragment() }
        public var asNotAuthenticatedError: AsNotAuthenticatedError? { _asInlineFragment() }
        public var asActorSuspendedError: AsActorSuspendedError? { _asInlineFragment() }
        public var asOrganizationPermissionError: AsOrganizationPermissionError? { _asInlineFragment() }

        /// FollowActor.AsFollowActorPayload
        ///
        /// Parent Type: `FollowActorPayload`
        nonisolated public struct AsFollowActorPayload: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = FollowActorMutation.Data.FollowActor
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.FollowActorPayload }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("followee", Followee.self),
            .field("follower", Follower.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            FollowActorMutation.Data.FollowActor.self,
            FollowActorMutation.Data.FollowActor.AsFollowActorPayload.self
          ] }

          public var followee: Followee { __data["followee"] }
          public var follower: Follower { __data["follower"] }

          /// FollowActor.AsFollowActorPayload.Followee
          ///
          /// Parent Type: `Actor`
          nonisolated public struct Followee: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .fragment(RelationshipFields.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              FollowActorMutation.Data.FollowActor.AsFollowActorPayload.Followee.self,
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

          /// FollowActor.AsFollowActorPayload.Follower
          ///
          /// Parent Type: `Actor`
          nonisolated public struct Follower: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Actor }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("id", HackersPub.ID.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              FollowActorMutation.Data.FollowActor.AsFollowActorPayload.Follower.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
          }
        }

        /// FollowActor.AsInvalidInputError
        ///
        /// Parent Type: `InvalidInputError`
        nonisolated public struct AsInvalidInputError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = FollowActorMutation.Data.FollowActor
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.InvalidInputError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("inputPath", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            FollowActorMutation.Data.FollowActor.self,
            FollowActorMutation.Data.FollowActor.AsInvalidInputError.self
          ] }

          public var inputPath: String { __data["inputPath"] }
        }

        /// FollowActor.AsNotAuthenticatedError
        ///
        /// Parent Type: `NotAuthenticatedError`
        nonisolated public struct AsNotAuthenticatedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = FollowActorMutation.Data.FollowActor
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthenticatedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthenticated", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            FollowActorMutation.Data.FollowActor.self,
            FollowActorMutation.Data.FollowActor.AsNotAuthenticatedError.self
          ] }

          public var notAuthenticated: String { __data["notAuthenticated"] }
        }

        /// FollowActor.AsActorSuspendedError
        ///
        /// Parent Type: `ActorSuspendedError`
        nonisolated public struct AsActorSuspendedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = FollowActorMutation.Data.FollowActor
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorSuspendedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("suspendedUntil", HackersPub.DateTime?.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            FollowActorMutation.Data.FollowActor.self,
            FollowActorMutation.Data.FollowActor.AsActorSuspendedError.self
          ] }

          /// When the suspension ends, or `null` for a permanent suspension.
          public var suspendedUntil: HackersPub.DateTime? { __data["suspendedUntil"] }
        }

        /// FollowActor.AsOrganizationPermissionError
        ///
        /// Parent Type: `OrganizationPermissionError`
        nonisolated public struct AsOrganizationPermissionError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = FollowActorMutation.Data.FollowActor
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.OrganizationPermissionError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("message", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            FollowActorMutation.Data.FollowActor.self,
            FollowActorMutation.Data.FollowActor.AsOrganizationPermissionError.self
          ] }

          /// Human-readable diagnostic. Use `__typename` for stable branching.
          public var message: String { __data["message"] }
        }
      }
    }
  }

}