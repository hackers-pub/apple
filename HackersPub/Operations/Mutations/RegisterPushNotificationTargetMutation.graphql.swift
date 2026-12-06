// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct RegisterPushNotificationTargetMutation: GraphQLMutation {
    public static let operationName: String = "RegisterPushNotificationTargetMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation RegisterPushNotificationTargetMutation($token: String!, $apnsEnvironment: ApnsEnvironment!) { registerPushNotificationTarget( input: { service: APNS, token: $token, apnsEnvironment: $apnsEnvironment } ) { __typename ... on RegisterPushNotificationTargetPayload { token } ... on InvalidInputError { inputPath } ... on NotAuthenticatedError { notAuthenticated } } }"#
      ))

    public var token: String
    public var apnsEnvironment: GraphQLEnum<ApnsEnvironment>

    public init(
      token: String,
      apnsEnvironment: GraphQLEnum<ApnsEnvironment>
    ) {
      self.token = token
      self.apnsEnvironment = apnsEnvironment
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "token": token,
      "apnsEnvironment": apnsEnvironment
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("registerPushNotificationTarget", RegisterPushNotificationTarget.self, arguments: ["input": [
          "service": "APNS",
          "token": .variable("token"),
          "apnsEnvironment": .variable("apnsEnvironment")
        ]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        RegisterPushNotificationTargetMutation.Data.self
      ] }

      /// Register or refresh a push notification target for the authenticated viewer. `APNS` and `FCM` require `token`; `WEB_PUSH` requires `endpoint`, `p256dh`, and `auth` from the browser `PushSubscription`. `APNS` targets are bound to the session that registers them and are removed when that session is signed out, revoked, or invalidated, so clients should register again after signing in. Registering an existing `APNS` token again rebinds it to the current account and session.
      public var registerPushNotificationTarget: RegisterPushNotificationTarget { __data["registerPushNotificationTarget"] }

      /// RegisterPushNotificationTarget
      ///
      /// Parent Type: `RegisterPushNotificationTargetResult`
      nonisolated public struct RegisterPushNotificationTarget: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.RegisterPushNotificationTargetResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsRegisterPushNotificationTargetPayload.self),
          .inlineFragment(AsInvalidInputError.self),
          .inlineFragment(AsNotAuthenticatedError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          RegisterPushNotificationTargetMutation.Data.RegisterPushNotificationTarget.self
        ] }

        public var asRegisterPushNotificationTargetPayload: AsRegisterPushNotificationTargetPayload? { _asInlineFragment() }
        public var asInvalidInputError: AsInvalidInputError? { _asInlineFragment() }
        public var asNotAuthenticatedError: AsNotAuthenticatedError? { _asInlineFragment() }

        /// RegisterPushNotificationTarget.AsRegisterPushNotificationTargetPayload
        ///
        /// Parent Type: `RegisterPushNotificationTargetPayload`
        nonisolated public struct AsRegisterPushNotificationTargetPayload: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = RegisterPushNotificationTargetMutation.Data.RegisterPushNotificationTarget
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.RegisterPushNotificationTargetPayload }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("token", String?.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            RegisterPushNotificationTargetMutation.Data.RegisterPushNotificationTarget.self,
            RegisterPushNotificationTargetMutation.Data.RegisterPushNotificationTarget.AsRegisterPushNotificationTargetPayload.self
          ] }

          /// `APNS` or `FCM` device token. `null` for browser Web Push targets.
          public var token: String? { __data["token"] }
        }

        /// RegisterPushNotificationTarget.AsInvalidInputError
        ///
        /// Parent Type: `InvalidInputError`
        nonisolated public struct AsInvalidInputError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = RegisterPushNotificationTargetMutation.Data.RegisterPushNotificationTarget
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.InvalidInputError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("inputPath", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            RegisterPushNotificationTargetMutation.Data.RegisterPushNotificationTarget.self,
            RegisterPushNotificationTargetMutation.Data.RegisterPushNotificationTarget.AsInvalidInputError.self
          ] }

          public var inputPath: String { __data["inputPath"] }
        }

        /// RegisterPushNotificationTarget.AsNotAuthenticatedError
        ///
        /// Parent Type: `NotAuthenticatedError`
        nonisolated public struct AsNotAuthenticatedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = RegisterPushNotificationTargetMutation.Data.RegisterPushNotificationTarget
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthenticatedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthenticated", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            RegisterPushNotificationTargetMutation.Data.RegisterPushNotificationTarget.self,
            RegisterPushNotificationTargetMutation.Data.RegisterPushNotificationTarget.AsNotAuthenticatedError.self
          ] }

          public var notAuthenticated: String { __data["notAuthenticated"] }
        }
      }
    }
  }

}