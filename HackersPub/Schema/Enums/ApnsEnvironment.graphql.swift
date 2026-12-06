// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) import ApolloAPI

public extension HackersPub {
  /// APNs environment that issued a device token. Apple only accepts a token on the APNs host of the environment that issued it, so iOS clients must report the environment of the build (from the `aps-environment` entitlement) when registering an `APNS` target.
  nonisolated enum ApnsEnvironment: String, EnumType {
    /// Token issued to an App Store, TestFlight, or other distribution build. Delivered through the production APNs host.
    case production = "PRODUCTION"
    /// Token issued to a development build (for example a debug build or the simulator). Delivered through the APNs sandbox host.
    case sandbox = "SANDBOX"
  }

}