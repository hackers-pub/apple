@preconcurrency import Apollo
import Foundation

/// Typed failures of the push target mutations. The coordinator logs them and retries on the
/// next activation or session change.
enum PushTargetRegistrationError: Error, Equatable {
    case invalidInput(inputPath: String)
    case notAuthenticated
    case graphQLError(String)
    case missingData
    case unexpectedResult(typename: String)
}

/// Registers this device's APNs token through the GraphQL API. Requests carry the session's bearer
/// token via `AuthInterceptor`, so the caller's `AuthRequestCredentialBinding` decides which
/// session the target is bound to.
struct GraphQLPushTargetRegistrar: PushTargetRegistering {
    let client: ApolloClient

    init(client: ApolloClient = apolloClient) {
        self.client = client
    }

    func register(token: String, environment: APNsEnvironment) async throws {
        let response = try await client.perform(
            mutation: HackersPub.RegisterPushNotificationTargetMutation(
                token: token,
                apnsEnvironment: .case(Self.graphQLEnvironment(environment))
            )
        )
        let result = response.data?.registerPushNotificationTarget
        try Self.validate(
            typename: result?.__typename,
            succeeded: result?.asRegisterPushNotificationTargetPayload != nil,
            invalidInputPath: result?.asInvalidInputError?.inputPath,
            graphQLErrorMessage: response.errors?.first.map { $0.message ?? "" }
        )
    }

    func unregister(token: String) async throws {
        let response = try await client.perform(
            mutation: HackersPub.UnregisterPushNotificationTargetMutation(token: token)
        )
        let result = response.data?.unregisterPushNotificationTarget
        try Self.validate(
            typename: result?.__typename,
            succeeded: result?.asUnregisterPushNotificationTargetPayload != nil,
            invalidInputPath: result?.asInvalidInputError?.inputPath,
            graphQLErrorMessage: response.errors?.first.map { $0.message ?? "" }
        )
    }

    static func graphQLEnvironment(_ environment: APNsEnvironment) -> HackersPub.ApnsEnvironment {
        switch environment {
        case .production:
            return .production
        case .sandbox:
            return .sandbox
        }
    }

    /// Maps a `RegisterPushNotificationTargetResult` / `UnregisterPushNotificationTargetResult`
    /// union member to success or a typed error.
    static func validate(
        typename: String?,
        succeeded: Bool,
        invalidInputPath: String?,
        graphQLErrorMessage: String?
    ) throws {
        if let graphQLErrorMessage {
            throw PushTargetRegistrationError.graphQLError(graphQLErrorMessage)
        }
        guard let typename else {
            throw PushTargetRegistrationError.missingData
        }
        if succeeded {
            return
        }
        if let invalidInputPath {
            throw PushTargetRegistrationError.invalidInput(inputPath: invalidInputPath)
        }
        if typename == "NotAuthenticatedError" {
            throw PushTargetRegistrationError.notAuthenticated
        }
        throw PushTargetRegistrationError.unexpectedResult(typename: typename)
    }
}
