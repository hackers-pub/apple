// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct PushNotificationPreviewPolicyQuery: GraphQLQuery {
    public static let operationName: String = "PushNotificationPreviewPolicyQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query PushNotificationPreviewPolicyQuery { viewer { __typename id pushNotificationPreviewPolicy } }"#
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
        PushNotificationPreviewPolicyQuery.Data.self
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
          .field("pushNotificationPreviewPolicy", GraphQLEnum<HackersPub.PushNotificationPreviewPolicy>.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PushNotificationPreviewPolicyQuery.Data.Viewer.self
        ] }

        public var id: HackersPub.ID { __data["id"] }
        /// Controls whether push notification payloads may include short post content previews. Only visible to viewers who can manage this account's settings and to moderators.
        public var pushNotificationPreviewPolicy: GraphQLEnum<HackersPub.PushNotificationPreviewPolicy> { __data["pushNotificationPreviewPolicy"] }
      }
    }
  }

}