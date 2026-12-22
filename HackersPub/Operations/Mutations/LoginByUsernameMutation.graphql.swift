// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct LoginByUsernameMutation: GraphQLMutation {
    public static let operationName: String = "LoginByUsernameMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation LoginByUsernameMutation($username: String!, $locale: Locale!, $verifyUrl: URITemplate!) { loginByUsername(username: $username, locale: $locale, verifyUrl: $verifyUrl) { __typename ... on LoginChallenge { token } ... on AccountNotFoundError { query } ... on EmailLoginUnavailableError { emailLoginUnavailable } ... on LoginEmailDeliveryFailedError { emailDeliveryFailed } ... on LoginRateLimitedError { retryAfter } } }"#
      ))

    public var username: String
    public var locale: Locale
    public var verifyUrl: URITemplate

    public init(
      username: String,
      locale: Locale,
      verifyUrl: URITemplate
    ) {
      self.username = username
      self.locale = locale
      self.verifyUrl = verifyUrl
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "username": username,
      "locale": locale,
      "verifyUrl": verifyUrl
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("loginByUsername", LoginByUsername.self, arguments: [
          "username": .variable("username"),
          "locale": .variable("locale"),
          "verifyUrl": .variable("verifyUrl")
        ]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        LoginByUsernameMutation.Data.self
      ] }

      /// Initiate passwordless sign-in by username. Sends a magic link to all verified email addresses when email sign-in is enabled; otherwise sends a passkey-only notice with an indistinguishable, unusable challenge. The link embeds `{token}` and `{code}` as URI Template variables in `verifyUrl`. Complete the flow by calling `completeLoginChallenge` with those values. An existing account without verified email addresses returns `EmailLoginUnavailableError`.
      public var loginByUsername: LoginByUsername { __data["loginByUsername"] }

      /// LoginByUsername
      ///
      /// Parent Type: `LoginResult`
      nonisolated public struct LoginByUsername: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.LoginResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsLoginChallenge.self),
          .inlineFragment(AsAccountNotFoundError.self),
          .inlineFragment(AsEmailLoginUnavailableError.self),
          .inlineFragment(AsLoginEmailDeliveryFailedError.self),
          .inlineFragment(AsLoginRateLimitedError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          LoginByUsernameMutation.Data.LoginByUsername.self
        ] }

        public var asLoginChallenge: AsLoginChallenge? { _asInlineFragment() }
        public var asAccountNotFoundError: AsAccountNotFoundError? { _asInlineFragment() }
        public var asEmailLoginUnavailableError: AsEmailLoginUnavailableError? { _asInlineFragment() }
        public var asLoginEmailDeliveryFailedError: AsLoginEmailDeliveryFailedError? { _asInlineFragment() }
        public var asLoginRateLimitedError: AsLoginRateLimitedError? { _asInlineFragment() }

        /// LoginByUsername.AsLoginChallenge
        ///
        /// Parent Type: `LoginChallenge`
        nonisolated public struct AsLoginChallenge: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = LoginByUsernameMutation.Data.LoginByUsername
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.LoginChallenge }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("token", HackersPub.UUID.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            LoginByUsernameMutation.Data.LoginByUsername.self,
            LoginByUsernameMutation.Data.LoginByUsername.AsLoginChallenge.self
          ] }

          public var token: HackersPub.UUID { __data["token"] }
        }

        /// LoginByUsername.AsAccountNotFoundError
        ///
        /// Parent Type: `AccountNotFoundError`
        nonisolated public struct AsAccountNotFoundError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = LoginByUsernameMutation.Data.LoginByUsername
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.AccountNotFoundError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("query", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            LoginByUsernameMutation.Data.LoginByUsername.self,
            LoginByUsernameMutation.Data.LoginByUsername.AsAccountNotFoundError.self
          ] }

          public var query: String { __data["query"] }
        }

        /// LoginByUsername.AsEmailLoginUnavailableError
        ///
        /// Parent Type: `EmailLoginUnavailableError`
        nonisolated public struct AsEmailLoginUnavailableError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = LoginByUsernameMutation.Data.LoginByUsername
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.EmailLoginUnavailableError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("emailLoginUnavailable", Bool.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            LoginByUsernameMutation.Data.LoginByUsername.self,
            LoginByUsernameMutation.Data.LoginByUsername.AsEmailLoginUnavailableError.self
          ] }

          /// Always `true`: no verification code was issued because the account has no verified email address.
          public var emailLoginUnavailable: Bool { __data["emailLoginUnavailable"] }
        }

        /// LoginByUsername.AsLoginEmailDeliveryFailedError
        ///
        /// Parent Type: `LoginEmailDeliveryFailedError`
        nonisolated public struct AsLoginEmailDeliveryFailedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = LoginByUsernameMutation.Data.LoginByUsername
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.LoginEmailDeliveryFailedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("emailDeliveryFailed", Bool.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            LoginByUsernameMutation.Data.LoginByUsername.self,
            LoginByUsernameMutation.Data.LoginByUsername.AsLoginEmailDeliveryFailedError.self
          ] }

          /// Always `true`: the provider did not accept any sign-in message.
          public var emailDeliveryFailed: Bool { __data["emailDeliveryFailed"] }
        }

        /// LoginByUsername.AsLoginRateLimitedError
        ///
        /// Parent Type: `LoginRateLimitedError`
        nonisolated public struct AsLoginRateLimitedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = LoginByUsernameMutation.Data.LoginByUsername
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.LoginRateLimitedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("retryAfter", Int.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            LoginByUsernameMutation.Data.LoginByUsername.self,
            LoginByUsernameMutation.Data.LoginByUsername.AsLoginRateLimitedError.self
          ] }

          /// Seconds until the throttle window resets.
          public var retryAfter: Int { __data["retryAfter"] }
        }
      }
    }
  }

}