// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct ArticleByYearAndSlugQuery: GraphQLQuery {
    public static let operationName: String = "ArticleByYearAndSlugQuery"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"query ArticleByYearAndSlugQuery($handle: String!, $idOrYear: String!, $slug: String!) { articleByYearAndSlug(handle: $handle, idOrYear: $idOrYear, slug: $slug) { __typename id } }"#
      ))

    public var handle: String
    public var idOrYear: String
    public var slug: String

    public init(
      handle: String,
      idOrYear: String,
      slug: String
    ) {
      self.handle = handle
      self.idOrYear = idOrYear
      self.slug = slug
    }

    @_spi(Unsafe) public var __variables: Variables? { [
      "handle": handle,
      "idOrYear": idOrYear,
      "slug": slug
    ] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Query }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("articleByYearAndSlug", ArticleByYearAndSlug?.self, arguments: [
          "handle": .variable("handle"),
          "idOrYear": .variable("idOrYear"),
          "slug": .variable("slug")
        ]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        ArticleByYearAndSlugQuery.Data.self
      ] }

      /// Look up a locally-authored article by the author's handle, publication year, and URL slug. This is the resolver for the canonical article permalink path `/@{handle}/{year}/{slug}`.
      public var articleByYearAndSlug: ArticleByYearAndSlug? { __data["articleByYearAndSlug"] }

      /// ArticleByYearAndSlug
      ///
      /// Parent Type: `Article`
      nonisolated public struct ArticleByYearAndSlug: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Article }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", HackersPub.ID.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          ArticleByYearAndSlugQuery.Data.ArticleByYearAndSlug.self
        ] }

        public var id: HackersPub.ID { __data["id"] }
      }
    }
  }

}