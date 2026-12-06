import Foundation
@testable import HackersPub
import Testing

struct APNsEnvironmentTests {
    private func profile(entitlements: [String: Any]?) throws -> Data {
        var root: [String: Any] = ["Name": "HackersPub Development", "TeamIdentifier": ["883MRT4TF9"]]
        if let entitlements {
            root["Entitlements"] = entitlements
        }
        let plist = try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
        // A provisioning profile wraps the XML plist in a binary CMS envelope.
        var data = Data([0x30, 0x80, 0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02, 0xA0, 0x80])
        data.append(plist)
        data.append(Data([0x00, 0x00, 0xA0, 0x82, 0x0F, 0xFF, 0x3C, 0x2F]))
        return data
    }

    @Test func developmentProfileUsesSandbox() throws {
        let data = try profile(entitlements: ["aps-environment": "development"])
        #expect(APNsEnvironment.detect(provisioningProfile: data) == .sandbox)
        #expect(APNsEnvironment.detect(provisioningProfile: data, isSimulator: true) == .sandbox)
    }

    @Test func productionProfileUsesProduction() throws {
        let data = try profile(entitlements: ["aps-environment": "production"])
        #expect(APNsEnvironment.detect(provisioningProfile: data) == .production)
    }

    @Test func missingProfileUsesProductionOnDeviceAndSandboxInSimulator() {
        #expect(APNsEnvironment.detect(provisioningProfile: nil) == .production)
        #expect(APNsEnvironment.detect(provisioningProfile: nil, isSimulator: true) == .sandbox)
    }

    @Test func unreadableProfilesFallBackToProduction() throws {
        let garbage = Data((0 ..< 512).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
        #expect(APNsEnvironment.detect(provisioningProfile: garbage) == .production)
        #expect(APNsEnvironment.detect(provisioningProfile: Data()) == .production)

        let truncated = try profile(entitlements: ["aps-environment": "development"])
        let cut = truncated.prefix(truncated.count / 2)
        #expect(APNsEnvironment.detect(provisioningProfile: Data(cut)) == .production)

        let brokenXML = Data("<?xml version=\"1.0\"?><plist><dict><key>Entitlements</key></plist>".utf8)
        #expect(APNsEnvironment.detect(provisioningProfile: brokenXML) == .production)

        let withoutEntitlements = try profile(entitlements: nil)
        #expect(APNsEnvironment.detect(provisioningProfile: withoutEntitlements) == .production)

        let withoutPush = try profile(entitlements: ["application-identifier": "883MRT4TF9.pub.hackers.HackersPub"])
        #expect(APNsEnvironment.detect(provisioningProfile: withoutPush) == .production)

        let unknownValue = try profile(entitlements: ["aps-environment": "staging"])
        #expect(APNsEnvironment.detect(provisioningProfile: unknownValue) == .production)
    }

    @Test func extractsTheEntitlementFromTheEmbeddedPlist() throws {
        let data = try profile(entitlements: ["aps-environment": "development"])
        #expect(APNsEnvironment.apsEnvironmentEntitlement(inProvisioningProfile: data) == "development")
    }
}
