// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct UnregisterPushNotificationTargetMutation: GraphQLMutation {
    public static let operationName: String = "UnregisterPushNotificationTargetMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation UnregisterPushNotificationTargetMutation($token: String!) { unregisterPushNotificationTarget(input: { service: APNS, token: $token }) { __typename ... on UnregisterPushNotificationTargetPayload { unregistered } ... on InvalidInputError { inputPath } ... on NotAuthenticatedError { notAuthenticated } } }"#
      ))

    public var token: String

    public init(token: String) {
      self.token = token
    }

    @_spi(Unsafe) public var __variables: Variables? { ["token": token] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("unregisterPushNotificationTarget", UnregisterPushNotificationTarget.self, arguments: ["input": [
          "service": "APNS",
          "token": .variable("token")
        ]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        UnregisterPushNotificationTargetMutation.Data.self
      ] }

      /// Remove a push notification target owned by the authenticated viewer. `APNS` and `FCM` identify targets by `token`; `WEB_PUSH` identifies targets by `endpoint`. An `APNS` target is only removed when it was registered by the calling session (or predates session binding), so a delayed request from an older session cannot remove a token that a newer session has registered again.
      public var unregisterPushNotificationTarget: UnregisterPushNotificationTarget { __data["unregisterPushNotificationTarget"] }

      /// UnregisterPushNotificationTarget
      ///
      /// Parent Type: `UnregisterPushNotificationTargetResult`
      nonisolated public struct UnregisterPushNotificationTarget: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.UnregisterPushNotificationTargetResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsUnregisterPushNotificationTargetPayload.self),
          .inlineFragment(AsInvalidInputError.self),
          .inlineFragment(AsNotAuthenticatedError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          UnregisterPushNotificationTargetMutation.Data.UnregisterPushNotificationTarget.self
        ] }

        public var asUnregisterPushNotificationTargetPayload: AsUnregisterPushNotificationTargetPayload? { _asInlineFragment() }
        public var asInvalidInputError: AsInvalidInputError? { _asInlineFragment() }
        public var asNotAuthenticatedError: AsNotAuthenticatedError? { _asInlineFragment() }

        /// UnregisterPushNotificationTarget.AsUnregisterPushNotificationTargetPayload
        ///
        /// Parent Type: `UnregisterPushNotificationTargetPayload`
        nonisolated public struct AsUnregisterPushNotificationTargetPayload: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = UnregisterPushNotificationTargetMutation.Data.UnregisterPushNotificationTarget
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.UnregisterPushNotificationTargetPayload }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("unregistered", Bool.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            UnregisterPushNotificationTargetMutation.Data.UnregisterPushNotificationTarget.self,
            UnregisterPushNotificationTargetMutation.Data.UnregisterPushNotificationTarget.AsUnregisterPushNotificationTargetPayload.self
          ] }

          /// `true` when an owned target was deleted. `false` when the target did not exist, belonged to a different account, or (for `APNS`) was registered by a different session.
          public var unregistered: Bool { __data["unregistered"] }
        }

        /// UnregisterPushNotificationTarget.AsInvalidInputError
        ///
        /// Parent Type: `InvalidInputError`
        nonisolated public struct AsInvalidInputError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = UnregisterPushNotificationTargetMutation.Data.UnregisterPushNotificationTarget
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.InvalidInputError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("inputPath", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            UnregisterPushNotificationTargetMutation.Data.UnregisterPushNotificationTarget.self,
            UnregisterPushNotificationTargetMutation.Data.UnregisterPushNotificationTarget.AsInvalidInputError.self
          ] }

          public var inputPath: String { __data["inputPath"] }
        }

        /// UnregisterPushNotificationTarget.AsNotAuthenticatedError
        ///
        /// Parent Type: `NotAuthenticatedError`
        nonisolated public struct AsNotAuthenticatedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = UnregisterPushNotificationTargetMutation.Data.UnregisterPushNotificationTarget
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthenticatedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthenticated", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            UnregisterPushNotificationTargetMutation.Data.UnregisterPushNotificationTarget.self,
            UnregisterPushNotificationTargetMutation.Data.UnregisterPushNotificationTarget.AsNotAuthenticatedError.self
          ] }

          public var notAuthenticated: String { __data["notAuthenticated"] }
        }
      }
    }
  }

}