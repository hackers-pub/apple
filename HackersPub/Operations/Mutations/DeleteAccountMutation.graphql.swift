// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct DeleteAccountMutation: GraphQLMutation {
    public static let operationName: String = "DeleteAccountMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation DeleteAccountMutation($id: ID!) { deleteAccount(input: { id: $id }) { __typename ... on DeleteAccountPayload { deletedAccountId username } ... on AccountDeletionUnavailableError { unavailable } ... on LastOrganizationAdminError { message } ... on LastOrganizationMemberError { message } ... on InvalidInputError { inputPath } ... on NotAuthenticatedError { notAuthenticated } ... on NotAuthorizedError { notAuthorized } } }"#
      ))

    public var id: ID

    public init(id: ID) {
      self.id = id
    }

    @_spi(Unsafe) public var __variables: Variables? { ["id": id] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("deleteAccount", DeleteAccount.self, arguments: ["input": ["id": .variable("id")]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        DeleteAccountMutation.Data.self
      ] }

      public var deleteAccount: DeleteAccount { __data["deleteAccount"] }

      /// DeleteAccount
      ///
      /// Parent Type: `DeleteAccountResult`
      nonisolated public struct DeleteAccount: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.DeleteAccountResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsDeleteAccountPayload.self),
          .inlineFragment(AsAccountDeletionUnavailableError.self),
          .inlineFragment(AsLastOrganizationAdminError.self),
          .inlineFragment(AsLastOrganizationMemberError.self),
          .inlineFragment(AsInvalidInputError.self),
          .inlineFragment(AsNotAuthenticatedError.self),
          .inlineFragment(AsNotAuthorizedError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          DeleteAccountMutation.Data.DeleteAccount.self
        ] }

        public var asDeleteAccountPayload: AsDeleteAccountPayload? { _asInlineFragment() }
        public var asAccountDeletionUnavailableError: AsAccountDeletionUnavailableError? { _asInlineFragment() }
        public var asLastOrganizationAdminError: AsLastOrganizationAdminError? { _asInlineFragment() }
        public var asLastOrganizationMemberError: AsLastOrganizationMemberError? { _asInlineFragment() }
        public var asInvalidInputError: AsInvalidInputError? { _asInlineFragment() }
        public var asNotAuthenticatedError: AsNotAuthenticatedError? { _asInlineFragment() }
        public var asNotAuthorizedError: AsNotAuthorizedError? { _asInlineFragment() }

        /// DeleteAccount.AsDeleteAccountPayload
        ///
        /// Parent Type: `DeleteAccountPayload`
        nonisolated public struct AsDeleteAccountPayload: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = DeleteAccountMutation.Data.DeleteAccount
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.DeleteAccountPayload }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("deletedAccountId", HackersPub.ID.self),
            .field("username", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            DeleteAccountMutation.Data.DeleteAccount.self,
            DeleteAccountMutation.Data.DeleteAccount.AsDeleteAccountPayload.self
          ] }

          /// The global `Account` id that was deleted. Clients can use this to evict viewer/account records after the mutation succeeds.
          public var deletedAccountId: HackersPub.ID { __data["deletedAccountId"] }
          /// The deleted account's current `username`, which is now reserved and cannot be reused by signup or rename flows.
          public var username: String { __data["username"] }
        }

        /// DeleteAccount.AsAccountDeletionUnavailableError
        ///
        /// Parent Type: `AccountDeletionUnavailableError`
        nonisolated public struct AsAccountDeletionUnavailableError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = DeleteAccountMutation.Data.DeleteAccount
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.AccountDeletionUnavailableError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("unavailable", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            DeleteAccountMutation.Data.DeleteAccount.self,
            DeleteAccountMutation.Data.DeleteAccount.AsAccountDeletionUnavailableError.self
          ] }

          /// Always an empty string. Use the type name for branching and show a generic account-deletion-unavailable message.
          public var unavailable: String { __data["unavailable"] }
        }

        /// DeleteAccount.AsLastOrganizationAdminError
        ///
        /// Parent Type: `LastOrganizationAdminError`
        nonisolated public struct AsLastOrganizationAdminError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = DeleteAccountMutation.Data.DeleteAccount
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.LastOrganizationAdminError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("message", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            DeleteAccountMutation.Data.DeleteAccount.self,
            DeleteAccountMutation.Data.DeleteAccount.AsLastOrganizationAdminError.self
          ] }

          /// Human-readable diagnostic. Use `__typename` for stable branching.
          public var message: String { __data["message"] }
        }

        /// DeleteAccount.AsLastOrganizationMemberError
        ///
        /// Parent Type: `LastOrganizationMemberError`
        nonisolated public struct AsLastOrganizationMemberError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = DeleteAccountMutation.Data.DeleteAccount
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.LastOrganizationMemberError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("message", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            DeleteAccountMutation.Data.DeleteAccount.self,
            DeleteAccountMutation.Data.DeleteAccount.AsLastOrganizationMemberError.self
          ] }

          /// Human-readable diagnostic. Use `__typename` for stable branching.
          public var message: String { __data["message"] }
        }

        /// DeleteAccount.AsInvalidInputError
        ///
        /// Parent Type: `InvalidInputError`
        nonisolated public struct AsInvalidInputError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = DeleteAccountMutation.Data.DeleteAccount
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.InvalidInputError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("inputPath", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            DeleteAccountMutation.Data.DeleteAccount.self,
            DeleteAccountMutation.Data.DeleteAccount.AsInvalidInputError.self
          ] }

          public var inputPath: String { __data["inputPath"] }
        }

        /// DeleteAccount.AsNotAuthenticatedError
        ///
        /// Parent Type: `NotAuthenticatedError`
        nonisolated public struct AsNotAuthenticatedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = DeleteAccountMutation.Data.DeleteAccount
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthenticatedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthenticated", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            DeleteAccountMutation.Data.DeleteAccount.self,
            DeleteAccountMutation.Data.DeleteAccount.AsNotAuthenticatedError.self
          ] }

          public var notAuthenticated: String { __data["notAuthenticated"] }
        }

        /// DeleteAccount.AsNotAuthorizedError
        ///
        /// Parent Type: `NotAuthorizedError`
        nonisolated public struct AsNotAuthorizedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = DeleteAccountMutation.Data.DeleteAccount
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthorizedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthorized", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            DeleteAccountMutation.Data.DeleteAccount.self,
            DeleteAccountMutation.Data.DeleteAccount.AsNotAuthorizedError.self
          ] }

          public var notAuthorized: String { __data["notAuthorized"] }
        }
      }
    }
  }

}