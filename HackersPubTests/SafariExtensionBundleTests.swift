import Foundation
import Testing

struct SafariExtensionBundleTests {
    private var extensionRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("HackersPubSafariExtension")
    }

    @Test func infoPlistConfiguresSafariWebExtensionPointAndHandler() throws {
        let plistURL = extensionRootURL.appendingPathComponent("Info.plist")
        let data = try Data(contentsOf: plistURL)
        let raw = try PropertyListSerialization.propertyList(from: data, format: nil)
        let plist = try #require(raw as? [String: Any])
        let nsExtension = try #require(plist["NSExtension"] as? [String: Any])

        #expect(nsExtension["NSExtensionPointIdentifier"] as? String == "com.apple.Safari.web-extension")
        #expect(
            nsExtension["NSExtensionPrincipalClass"] as? String
                == "$(PRODUCT_MODULE_NAME).SafariWebExtensionHandler"
        )
    }

    @Test func manifestReferencesExistingResourcesAndUsesManifestV3() throws {
        let resourcesURL = extensionRootURL.appendingPathComponent("Resources")
        let manifestURL = resourcesURL.appendingPathComponent("manifest.json")
        let data = try Data(contentsOf: manifestURL)
        let manifest = try #require(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        #expect(manifest["manifest_version"] as? Int == 3)
        #expect(manifest["default_locale"] as? String == "en")

        let icons = try #require(manifest["icons"] as? [String: String])
        for (_, relativePath) in icons {
            let iconURL = resourcesURL.appendingPathComponent(relativePath)
            #expect(
                FileManager.default.fileExists(atPath: iconURL.path),
                "Missing icon resource: \(relativePath)"
            )
        }

        let action = try #require(manifest["action"] as? [String: Any])
        let popupPath = try #require(action["default_popup"] as? String)
        let toolbarIconPath = try #require(action["default_icon"] as? String)
        #expect(FileManager.default.fileExists(atPath: resourcesURL.appendingPathComponent(popupPath).path))
        #expect(FileManager.default.fileExists(atPath: resourcesURL.appendingPathComponent(toolbarIconPath).path))

        let background = try #require(manifest["background"] as? [String: Any])
        let backgroundScripts = try #require(background["scripts"] as? [String])
        for script in backgroundScripts {
            #expect(FileManager.default.fileExists(atPath: resourcesURL.appendingPathComponent(script).path))
        }

        let contentScripts = try #require(manifest["content_scripts"] as? [[String: Any]])
        let firstEntry = try #require(contentScripts.first)
        let jsFiles = try #require(firstEntry["js"] as? [String])
        #expect(jsFiles == ["activitypub-core.js", "content.js"])
        for script in jsFiles {
            #expect(FileManager.default.fileExists(atPath: resourcesURL.appendingPathComponent(script).path))
        }
    }

    @Test func extensionLocalizationsHaveIdenticalMessageKeys() throws {
        let localesURL = extensionRootURL.appendingPathComponent("Resources/_locales")
        let enURL = localesURL.appendingPathComponent("en/messages.json")
        let koURL = localesURL.appendingPathComponent("ko/messages.json")

        let enMessages = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: enURL)) as? [String: Any]
        )
        let koMessages = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: koURL)) as? [String: Any]
        )

        #expect(Set(enMessages.keys) == Set(koMessages.keys))
        #expect(!enMessages.isEmpty)
    }
}
