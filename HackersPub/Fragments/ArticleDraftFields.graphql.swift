// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct ArticleDraftFields: HackersPub.SelectionSet, Fragment {
    public static var fragmentDefinition: StaticString {
      #"fragment ArticleDraftFields on ArticleDraft { __typename id uuid revision title content contentHtml tags created updated }"#
    }

    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.ArticleDraft }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("__typename", String.self),
      .field("id", HackersPub.ID.self),
      .field("uuid", HackersPub.UUID.self),
      .field("revision", Int.self),
      .field("title", String.self),
      .field("content", HackersPub.Markdown.self),
      .field("contentHtml", HackersPub.HTML.self),
      .field("tags", [String].self),
      .field("created", HackersPub.DateTime.self),
      .field("updated", HackersPub.DateTime.self),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      ArticleDraftFields.self
    ] }

    public var id: HackersPub.ID { __data["id"] }
    public var uuid: HackersPub.UUID { __data["uuid"] }
    /// Optimistic concurrency token. Send it back as the `revision` input of `saveArticleDraft` (or `moveArticleDraftToOrganization` / `publishArticleDraft`) to update this exact version; a mismatch is reported as `ArticleDraftConflictError` instead of overwriting.
    public var revision: Int { __data["revision"] }
    public var title: String { __data["title"] }
    public var content: HackersPub.Markdown { __data["content"] }
    /// The rendered HTML of the draft's markdown content. Draft media are resolved to their object storage URLs; note that those URLs are not access-controlled beyond being hard to guess, so a shared URL keeps working for anyone who already has it.
    public var contentHtml: HackersPub.HTML { __data["contentHtml"] }
    public var tags: [String] { __data["tags"] }
    public var created: HackersPub.DateTime { __data["created"] }
    public var updated: HackersPub.DateTime { __data["updated"] }
  }

}