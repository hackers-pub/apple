// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct VoteOnPollMutation: GraphQLMutation {
    public static let operationName: String = "VoteOnPollMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation VoteOnPollMutation($questionId: ID!, $optionIndices: [Int!]!) { voteOnPoll(input: { questionId: $questionId, optionIndices: $optionIndices }) { __typename ... on VoteOnPollPayload { question { __typename id } poll { __typename ...PollFields } } ... on InvalidInputError { inputPath } ... on NotAuthenticatedError { notAuthenticated } ... on ActorSuspendedError { suspendedUntil } ... on OrganizationPermissionError { message } } }"#,
        fragments: [PollFields.self]
      ))

    public var questionId: ID
    public var optionIndices: [Int32]

    public init(
      questionId: ID,
      optionIndices: [Int32]
    ) {
      self.questionId = questionId
      self.optionIndices = optionIndices
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "questionId": questionId,
      "optionIndices": optionIndices
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("voteOnPoll", VoteOnPoll.self, arguments: ["input": [
          "questionId": .variable("questionId"),
          "optionIndices": .variable("optionIndices")
        ]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        VoteOnPollMutation.Data.self
      ] }

      public var voteOnPoll: VoteOnPoll { __data["voteOnPoll"] }

      /// VoteOnPoll
      ///
      /// Parent Type: `VoteOnPollResult`
      nonisolated public struct VoteOnPoll: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.VoteOnPollResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsVoteOnPollPayload.self),
          .inlineFragment(AsInvalidInputError.self),
          .inlineFragment(AsNotAuthenticatedError.self),
          .inlineFragment(AsActorSuspendedError.self),
          .inlineFragment(AsOrganizationPermissionError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          VoteOnPollMutation.Data.VoteOnPoll.self
        ] }

        public var asVoteOnPollPayload: AsVoteOnPollPayload? { _asInlineFragment() }
        public var asInvalidInputError: AsInvalidInputError? { _asInlineFragment() }
        public var asNotAuthenticatedError: AsNotAuthenticatedError? { _asInlineFragment() }
        public var asActorSuspendedError: AsActorSuspendedError? { _asInlineFragment() }
        public var asOrganizationPermissionError: AsOrganizationPermissionError? { _asInlineFragment() }

        /// VoteOnPoll.AsVoteOnPollPayload
        ///
        /// Parent Type: `VoteOnPollPayload`
        nonisolated public struct AsVoteOnPollPayload: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = VoteOnPollMutation.Data.VoteOnPoll
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.VoteOnPollPayload }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("question", Question.self),
            .field("poll", Poll.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            VoteOnPollMutation.Data.VoteOnPoll.self,
            VoteOnPollMutation.Data.VoteOnPoll.AsVoteOnPollPayload.self
          ] }

          /// The voted `Question`, with poll state reflecting the viewer's new selection.
          public var question: Question { __data["question"] }
          /// The updated poll after replacing the viewer's previous votes.
          public var poll: Poll { __data["poll"] }

          /// VoteOnPoll.AsVoteOnPollPayload.Question
          ///
          /// Parent Type: `Question`
          nonisolated public struct Question: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Question }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("id", HackersPub.ID.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              VoteOnPollMutation.Data.VoteOnPoll.AsVoteOnPollPayload.Question.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
          }

          /// VoteOnPoll.AsVoteOnPollPayload.Poll
          ///
          /// Parent Type: `Poll`
          nonisolated public struct Poll: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Poll }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .fragment(PollFields.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              VoteOnPollMutation.Data.VoteOnPoll.AsVoteOnPollPayload.Poll.self,
              PollFields.self
            ] }

            public var id: HackersPub.ID { __data["id"] }
            /// When voting closes. Votes submitted after this time are rejected.
            public var ends: HackersPub.DateTime { __data["ends"] }
            /// Whether the voting period has ended (`ends <= now()`).
            public var closed: Bool { __data["closed"] }
            /// Whether voters may select more than one option. When `false`, each voter may choose exactly one option.
            public var multiple: Bool { __data["multiple"] }
            /// Whether the authenticated viewer has cast at least one vote in this poll. Always `false` for unauthenticated requests.
            public var viewerHasVoted: Bool { __data["viewerHasVoted"] }
            /// The poll's voting options, ordered by their display index.
            public var options: [Option] { __data["options"] }
            /// Actors who have voted in this poll (deduplicated across options). Actors whose content is hidden by a moderation sanction (banned local or federation-blocked remote) are excluded from both the edges and `totalCount`.
            public var voters: Voters { __data["voters"] }

            public struct Fragments: FragmentContainer {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              public var pollFields: PollFields { _toFragment() }
            }

            public typealias Option = PollFields.Option

            public typealias Voters = PollFields.Voters
          }
        }

        /// VoteOnPoll.AsInvalidInputError
        ///
        /// Parent Type: `InvalidInputError`
        nonisolated public struct AsInvalidInputError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = VoteOnPollMutation.Data.VoteOnPoll
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.InvalidInputError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("inputPath", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            VoteOnPollMutation.Data.VoteOnPoll.self,
            VoteOnPollMutation.Data.VoteOnPoll.AsInvalidInputError.self
          ] }

          public var inputPath: String { __data["inputPath"] }
        }

        /// VoteOnPoll.AsNotAuthenticatedError
        ///
        /// Parent Type: `NotAuthenticatedError`
        nonisolated public struct AsNotAuthenticatedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = VoteOnPollMutation.Data.VoteOnPoll
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthenticatedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthenticated", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            VoteOnPollMutation.Data.VoteOnPoll.self,
            VoteOnPollMutation.Data.VoteOnPoll.AsNotAuthenticatedError.self
          ] }

          public var notAuthenticated: String { __data["notAuthenticated"] }
        }

        /// VoteOnPoll.AsActorSuspendedError
        ///
        /// Parent Type: `ActorSuspendedError`
        nonisolated public struct AsActorSuspendedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = VoteOnPollMutation.Data.VoteOnPoll
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ActorSuspendedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("suspendedUntil", HackersPub.DateTime?.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            VoteOnPollMutation.Data.VoteOnPoll.self,
            VoteOnPollMutation.Data.VoteOnPoll.AsActorSuspendedError.self
          ] }

          /// When the suspension ends, or `null` for a permanent suspension.
          public var suspendedUntil: HackersPub.DateTime? { __data["suspendedUntil"] }
        }

        /// VoteOnPoll.AsOrganizationPermissionError
        ///
        /// Parent Type: `OrganizationPermissionError`
        nonisolated public struct AsOrganizationPermissionError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = VoteOnPollMutation.Data.VoteOnPoll
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.OrganizationPermissionError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("message", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            VoteOnPollMutation.Data.VoteOnPoll.self,
            VoteOnPollMutation.Data.VoteOnPoll.AsOrganizationPermissionError.self
          ] }

          /// Human-readable diagnostic. Use `__typename` for stable branching.
          public var message: String { __data["message"] }
        }
      }
    }
  }

}