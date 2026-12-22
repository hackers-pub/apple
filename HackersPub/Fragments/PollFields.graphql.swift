// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct PollFields: HackersPub.SelectionSet, Fragment {
    public static var fragmentDefinition: StaticString {
      #"fragment PollFields on Poll { __typename id ends closed multiple viewerHasVoted options { __typename index title viewerHasVoted votes { __typename totalCount } } voters { __typename totalCount } }"#
    }

    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Poll }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("__typename", String.self),
      .field("id", HackersPub.ID.self),
      .field("ends", HackersPub.DateTime.self),
      .field("closed", Bool.self),
      .field("multiple", Bool.self),
      .field("viewerHasVoted", Bool.self),
      .field("options", [Option].self),
      .field("voters", Voters.self),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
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

    /// Option
    ///
    /// Parent Type: `PollOption`
    nonisolated public struct Option: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PollOption }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("index", Int.self),
        .field("title", String.self),
        .field("viewerHasVoted", Bool.self),
        .field("votes", Votes.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PollFields.Option.self
      ] }

      /// Zero-based display order index for this option.
      public var index: Int { __data["index"] }
      /// Human-readable option label exactly as stored for the poll.
      public var title: String { __data["title"] }
      /// Whether the authenticated viewer voted for this specific option. Always `false` for unauthenticated requests.
      public var viewerHasVoted: Bool { __data["viewerHasVoted"] }
      /// Votes cast for this option. Use `PollOption.viewerHasVoted` for the current viewer's selected state. Votes by sanction-hidden actors (banned local or federation-blocked remote) are excluded from both the edges and `totalCount`.
      public var votes: Votes { __data["votes"] }

      /// Option.Votes
      ///
      /// Parent Type: `PollOptionVotesConnection`
      nonisolated public struct Votes: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PollOptionVotesConnection }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("totalCount", Int.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PollFields.Option.Votes.self
        ] }

        /// Number of votes for this option, independent of the current page size and excluding votes by sanction-hidden actors, so it matches the (also sanction-filtered) edges.
        public var totalCount: Int { __data["totalCount"] }
      }
    }

    /// Voters
    ///
    /// Parent Type: `PollVotersConnection`
    nonisolated public struct Voters: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PollVotersConnection }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("totalCount", Int.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PollFields.Voters.self
      ] }

      /// Number of distinct actors who have voted in this poll, independent of the current page size and excluding sanction-hidden actors, so it matches the (also sanction-filtered) edges.
      public var totalCount: Int { __data["totalCount"] }
    }
  }

}