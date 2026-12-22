// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct PostMediumFields: HackersPub.SelectionSet, Fragment {
    public static var fragmentDefinition: StaticString {
      #"fragment PostMediumFields on PostMedium { __typename url thumbnailUrl alt height width type sensitive }"#
    }

    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.PostMedium }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("__typename", String.self),
      .field("url", HackersPub.URL.self),
      .field("thumbnailUrl", String?.self),
      .field("alt", String?.self),
      .field("height", Int?.self),
      .field("width", Int?.self),
      .field("type", HackersPub.MediaType.self),
      .field("sensitive", Bool.self),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      PostMediumFields.self
    ] }

    public var url: HackersPub.URL { __data["url"] }
    public var thumbnailUrl: String? { __data["thumbnailUrl"] }
    public var alt: String? { __data["alt"] }
    public var height: Int? { __data["height"] }
    public var width: Int? { __data["width"] }
    public var type: HackersPub.MediaType { __data["type"] }
    public var sensitive: Bool { __data["sensitive"] }
  }

}