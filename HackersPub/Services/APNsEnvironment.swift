import Foundation
import os

/// APNs gateway that issued this build's device tokens. The backend stores it per token so a
/// development-signed build is delivered through the sandbox gateway.
enum APNsEnvironment: String, Codable, Sendable {
    case production
    case sandbox

    /// The environment of the running build, read from its embedded provisioning profile.
    static let current: APNsEnvironment = {
        let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision")
        let data = url.flatMap { try? Data(contentsOf: $0) }
        #if targetEnvironment(simulator)
            let isSimulator = true
        #else
            let isSimulator = false
        #endif
        return detect(provisioningProfile: data, isSimulator: isSimulator)
    }()

    /// App Store builds carry no `embedded.mobileprovision`, so a missing profile means production.
    /// Simulator builds are unsigned and register with the sandbox gateway.
    static func detect(provisioningProfile data: Data?, isSimulator: Bool = false) -> APNsEnvironment {
        guard let data else {
            return isSimulator ? .sandbox : .production
        }
        guard let value = apsEnvironmentEntitlement(inProvisioningProfile: data) else {
            #if DEBUG
                apnsEnvironmentLogger.debug("Unreadable aps-environment in embedded.mobileprovision; using production")
            #endif
            return .production
        }
        switch value {
        case "development":
            return .sandbox
        case "production":
            return .production
        default:
            #if DEBUG
                apnsEnvironmentLogger.debug("Unknown aps-environment value; using production")
            #endif
            return .production
        }
    }

    /// A provisioning profile is a signed CMS container whose payload is an XML property list.
    static func apsEnvironmentEntitlement(inProvisioningProfile data: Data) -> String? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound ..< data.endIndex)
        else {
            return nil
        }
        let plistData = data.subdata(in: start.lowerBound ..< end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil),
              let root = plist as? [String: Any],
              let entitlements = root["Entitlements"] as? [String: Any]
        else {
            return nil
        }
        return entitlements["aps-environment"] as? String
    }
}

private let apnsEnvironmentLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "pub.hackers.HackersPub",
    category: "apns-environment"
)
