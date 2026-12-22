import Foundation
import Testing

struct SafariWebExtensionHandlerTests {
    private func withStore(_ body: (SafariExtensionSettingsStore) throws -> Void) throws {
        let suiteName = "pub.hackers.HackersPub.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        try body(SafariExtensionSettingsStore(userDefaults: defaults))
    }

    @Test func getSettingsReturnsTheStoredSettings() throws {
        try withStore { store in
            store.save(SafariExtensionSettings(mode: .manual, disabledHosts: ["a.example"]))
            let reply = SafariWebExtensionHandler.handleMessage(["type": "get_settings"], store: store)

            #expect(reply["ok"] as? Bool == true)
            let settings = try #require(reply["settings"] as? [String: Any])
            #expect(settings["mode"] as? String == "manual")
            #expect(settings["disabledHosts"] as? [String] == ["a.example"])
            #expect(settings["excludeHackersPubFromAutoOpen"] as? Bool == true)
        }
    }

    @Test func saveSettingsNormalizesStoresAndEchoes() throws {
        try withStore { store in
            let reply = SafariWebExtensionHandler.handleMessage(
                ["type": "save_settings", "settings": ["mode": "auto", "disabledHosts": [" B.example "]]],
                store: store
            )

            #expect(reply["ok"] as? Bool == true)
            let settings = try #require(reply["settings"] as? [String: Any])
            #expect(settings["disabledHosts"] as? [String] == ["b.example"])
            #expect(store.load() == SafariExtensionSettings(mode: .auto, disabledHosts: ["b.example"]))
        }
    }

    @Test func invalidMessagesAreRefusedWithoutChangingSettings() throws {
        try withStore { store in
            let saved = store.save(SafariExtensionSettings(mode: .auto))
            let invalid: [[String: Any]?] = [
                nil,
                [:],
                ["type": "unknown"],
                ["type": "save_settings"],
                ["type": "save_settings", "settings": "auto"]
            ]
            for message in invalid {
                let reply = SafariWebExtensionHandler.handleMessage(message, store: store)
                #expect(reply["ok"] as? Bool == false)
                #expect(reply["settings"] == nil)
            }
            #expect(store.load() == saved)
        }
    }
}
