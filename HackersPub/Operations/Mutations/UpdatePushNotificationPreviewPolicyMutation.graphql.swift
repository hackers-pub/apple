// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct UpdatePushNotificationPreviewPolicyMutation: GraphQLMutation {
    public static let operationName: String = "UpdatePushNotificationPreviewPolicyMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation UpdatePushNotificationPreviewPolicyMutation($id: ID!, $policy: PushNotificationPreviewPolicy!) { updateAccount(input: { id: $id, pushNotificationPreviewPolicy: $policy }) { __typename account { __typename id pushNotificationPreviewPolicy } } }"#
      ))

    public var id: ID
    public var policy: GraphQLEnum<PushNotificationPreviewPolicy>

    public init(
      id: ID,
      policy: GraphQLEnum<PushNotificationPreviewPolicy>
    ) {
      self.id = id
      self.policy = policy
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "id": id,
      "policy": policy
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("updateAccount", UpdateAccount.self, arguments: ["input": [
          "id": .variable("id"),
          "pushNotificationPreviewPolicy": .variable("policy")
        ]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        UpdatePushNotificationPreviewPolicyMutation.Data.self
      ] }

      public var updateAccount: UpdateAccount { __data["updateAccount"] }

      /// UpdateAccount
      ///
      /// Parent Type: `UpdateAccountPayload`
      nonisolated public struct UpdateAccount: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.UpdateAccountPayload }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("account", Account.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          UpdatePushNotificationPreviewPolicyMutation.Data.UpdateAccount.self
        ] }

        public var account: Account { __data["account"] }

        /// UpdateAccount.Account
        ///
        /// Parent Type: `Account`
        nonisolated public struct Account: HackersPub.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Account }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("id", HackersPub.ID.self),
            .field("pushNotificationPreviewPolicy", GraphQLEnum<HackersPub.PushNotificationPreviewPolicy>.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            UpdatePushNotificationPreviewPolicyMutation.Data.UpdateAccount.Account.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          /// Controls whether push notification payloads may include short post content previews. Only visible to viewers who can manage this account's settings and to moderators.
          public var pushNotificationPreviewPolicy: GraphQLEnum<HackersPub.PushNotificationPreviewPolicy> { __data["pushNotificationPreviewPolicy"] }
        }
      }
    }
  }

}