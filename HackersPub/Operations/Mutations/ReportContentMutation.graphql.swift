// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct ReportContentMutation: GraphQLMutation {
    public static let operationName: String = "ReportContentMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation ReportContentMutation($targetId: ID!, $reason: String!, $forwardToRemote: Boolean) { reportContent( targetId: $targetId reason: $reason forwardToRemote: $forwardToRemote ) { __typename ... on Flag { id status } ... on InvalidInputError { inputPath } ... on DuplicateReportError { duplicateReport } ... on NotAuthenticatedError { notAuthenticated } } }"#
      ))

    public var targetId: ID
    public var reason: String
    public var forwardToRemote: GraphQLNullable<Bool>

    public init(
      targetId: ID,
      reason: String,
      forwardToRemote: GraphQLNullable<Bool>
    ) {
      self.targetId = targetId
      self.reason = reason
      self.forwardToRemote = forwardToRemote
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "targetId": targetId,
      "reason": reason,
      "forwardToRemote": forwardToRemote
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("reportContent", ReportContent.self, arguments: [
          "targetId": .variable("targetId"),
          "reason": .variable("reason"),
          "forwardToRemote": .variable("forwardToRemote")
        ]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        ReportContentMutation.Data.self
      ] }

      /// Report a post (`Note`, `Article`, or `Question`) or a user (`Actor`) for violating the code of conduct.  Requires authentication.  The free-form `reason` needs no knowledge of specific provisions; it must be between 10 and 4096 characters. Reports on the same target are grouped into one case for moderators, but each reporter can have only one open report per target (`DuplicateReportError` otherwise).  The reporter's identity is kept strictly confidential.
      public var reportContent: ReportContent { __data["reportContent"] }

      /// ReportContent
      ///
      /// Parent Type: `ReportContentResult`
      nonisolated public struct ReportContent: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.ReportContentResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsFlag.self),
          .inlineFragment(AsInvalidInputError.self),
          .inlineFragment(AsDuplicateReportError.self),
          .inlineFragment(AsNotAuthenticatedError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          ReportContentMutation.Data.ReportContent.self
        ] }

        public var asFlag: AsFlag? { _asInlineFragment() }
        public var asInvalidInputError: AsInvalidInputError? { _asInlineFragment() }
        public var asDuplicateReportError: AsDuplicateReportError? { _asInlineFragment() }
        public var asNotAuthenticatedError: AsNotAuthenticatedError? { _asInlineFragment() }

        /// ReportContent.AsFlag
        ///
        /// Parent Type: `Flag`
        nonisolated public struct AsFlag: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = ReportContentMutation.Data.ReportContent
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Flag }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("id", HackersPub.ID.self),
            .field("status", GraphQLEnum<HackersPub.FlagStatus>.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ReportContentMutation.Data.ReportContent.self,
            ReportContentMutation.Data.ReportContent.AsFlag.self
          ] }

          public var id: HackersPub.ID { __data["id"] }
          /// The report's processing status.
          public var status: GraphQLEnum<HackersPub.FlagStatus> { __data["status"] }
        }

        /// ReportContent.AsInvalidInputError
        ///
        /// Parent Type: `InvalidInputError`
        nonisolated public struct AsInvalidInputError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = ReportContentMutation.Data.ReportContent
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.InvalidInputError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("inputPath", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ReportContentMutation.Data.ReportContent.self,
            ReportContentMutation.Data.ReportContent.AsInvalidInputError.self
          ] }

          public var inputPath: String { __data["inputPath"] }
        }

        /// ReportContent.AsDuplicateReportError
        ///
        /// Parent Type: `DuplicateReportError`
        nonisolated public struct AsDuplicateReportError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = ReportContentMutation.Data.ReportContent
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.DuplicateReportError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("duplicateReport", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ReportContentMutation.Data.ReportContent.self,
            ReportContentMutation.Data.ReportContent.AsDuplicateReportError.self
          ] }

          /// Placeholder field; always an empty string.
          public var duplicateReport: String { __data["duplicateReport"] }
        }

        /// ReportContent.AsNotAuthenticatedError
        ///
        /// Parent Type: `NotAuthenticatedError`
        nonisolated public struct AsNotAuthenticatedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = ReportContentMutation.Data.ReportContent
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthenticatedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthenticated", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            ReportContentMutation.Data.ReportContent.self,
            ReportContentMutation.Data.ReportContent.AsNotAuthenticatedError.self
          ] }

          public var notAuthenticated: String { __data["notAuthenticated"] }
        }
      }
    }
  }

}