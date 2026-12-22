// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

public extension HackersPub {
  nonisolated struct AcceptOrganizationInvitationMutation: GraphQLMutation {
    public static let operationName: String = "AcceptOrganizationInvitationMutation"
    public static let operationDocument: ApolloAPI.OperationDocument = .init(
      definition: .init(
        #"mutation AcceptOrganizationInvitationMutation($organizationId: ID!) { acceptOrganizationInvitation(input: { organizationId: $organizationId }) { __typename ... on AcceptOrganizationInvitationPayload { membership { __typename role accepted organization { __typename id name handle } } } ... on OrganizationMembershipError { message } ... on NotAuthenticatedError { notAuthenticated } ... on NotAuthorizedError { notAuthorized } } }"#
      ))

    public var organizationId: ID

    public init(organizationId: ID) {
      self.organizationId = organizationId
    }

    @_spi(Unsafe) public var __variables: Variables? { ["organizationId": organizationId] }

    nonisolated public struct Data: HackersPub.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Mutation }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("acceptOrganizationInvitation", AcceptOrganizationInvitation.self, arguments: ["input": ["organizationId": .variable("organizationId")]]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        AcceptOrganizationInvitationMutation.Data.self
      ] }

      public var acceptOrganizationInvitation: AcceptOrganizationInvitation { __data["acceptOrganizationInvitation"] }

      /// AcceptOrganizationInvitation
      ///
      /// Parent Type: `AcceptOrganizationInvitationResult`
      nonisolated public struct AcceptOrganizationInvitation: HackersPub.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Unions.AcceptOrganizationInvitationResult }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsAcceptOrganizationInvitationPayload.self),
          .inlineFragment(AsOrganizationMembershipError.self),
          .inlineFragment(AsNotAuthenticatedError.self),
          .inlineFragment(AsNotAuthorizedError.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation.self
        ] }

        public var asAcceptOrganizationInvitationPayload: AsAcceptOrganizationInvitationPayload? { _asInlineFragment() }
        public var asOrganizationMembershipError: AsOrganizationMembershipError? { _asInlineFragment() }
        public var asNotAuthenticatedError: AsNotAuthenticatedError? { _asInlineFragment() }
        public var asNotAuthorizedError: AsNotAuthorizedError? { _asInlineFragment() }

        /// AcceptOrganizationInvitation.AsAcceptOrganizationInvitationPayload
        ///
        /// Parent Type: `AcceptOrganizationInvitationPayload`
        nonisolated public struct AsAcceptOrganizationInvitationPayload: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.AcceptOrganizationInvitationPayload }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("membership", Membership.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation.self,
            AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation.AsAcceptOrganizationInvitationPayload.self
          ] }

          /// The accepted organization membership.
          public var membership: Membership { __data["membership"] }

          /// AcceptOrganizationInvitation.AsAcceptOrganizationInvitationPayload.Membership
          ///
          /// Parent Type: `OrganizationMembership`
          nonisolated public struct Membership: HackersPub.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.OrganizationMembership }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("role", GraphQLEnum<HackersPub.OrganizationMemberRole>.self),
              .field("accepted", HackersPub.DateTime?.self),
              .field("organization", Organization.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation.AsAcceptOrganizationInvitationPayload.Membership.self
            ] }

            /// Role currently held by the member in this organization.
            public var role: GraphQLEnum<HackersPub.OrganizationMemberRole> { __data["role"] }
            /// When the invitation was accepted, or `null` for a pending invite.
            public var accepted: HackersPub.DateTime? { __data["accepted"] }
            /// The organization account this membership grants access to.
            public var organization: Organization { __data["organization"] }

            /// AcceptOrganizationInvitation.AsAcceptOrganizationInvitationPayload.Membership.Organization
            ///
            /// Parent Type: `Account`
            nonisolated public struct Organization: HackersPub.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.Account }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("id", HackersPub.ID.self),
                .field("name", String.self),
                .field("handle", String.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation.AsAcceptOrganizationInvitationPayload.Membership.Organization.self
              ] }

              public var id: HackersPub.ID { __data["id"] }
              /// The account holder's display name.  Empty when the account is permanently suspended (banned) and the viewer is neither the account holder nor a moderator (mirrors the redacted `Actor`).
              public var name: String { __data["name"] }
              /// Full fediverse handle including the instance host, e.g., @alice@hackers.pub. Suitable for display and for cross-instance @-mention targeting.
              public var handle: String { __data["handle"] }
            }
          }
        }

        /// AcceptOrganizationInvitation.AsOrganizationMembershipError
        ///
        /// Parent Type: `OrganizationMembershipError`
        nonisolated public struct AsOrganizationMembershipError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.OrganizationMembershipError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("message", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation.self,
            AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation.AsOrganizationMembershipError.self
          ] }

          /// Human-readable diagnostic. Use `__typename` for stable branching.
          public var message: String { __data["message"] }
        }

        /// AcceptOrganizationInvitation.AsNotAuthenticatedError
        ///
        /// Parent Type: `NotAuthenticatedError`
        nonisolated public struct AsNotAuthenticatedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthenticatedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthenticated", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation.self,
            AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation.AsNotAuthenticatedError.self
          ] }

          public var notAuthenticated: String { __data["notAuthenticated"] }
        }

        /// AcceptOrganizationInvitation.AsNotAuthorizedError
        ///
        /// Parent Type: `NotAuthorizedError`
        nonisolated public struct AsNotAuthorizedError: HackersPub.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { HackersPub.Objects.NotAuthorizedError }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("notAuthorized", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation.self,
            AcceptOrganizationInvitationMutation.Data.AcceptOrganizationInvitation.AsNotAuthorizedError.self
          ] }

          public var notAuthorized: String { __data["notAuthorized"] }
        }
      }
    }
  }

}