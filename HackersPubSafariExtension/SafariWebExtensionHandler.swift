import os.log
import SafariServices

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    private static let logger = Logger(
        subsystem: "pub.hackers.HackersPub.SafariExtension",
        category: "ExtensionHandler"
    )

    func beginRequest(with context: NSExtensionContext) {
        let request = context.inputItems.first as? NSExtensionItem
        let message = request?.userInfo?[SFExtensionMessageKey] as? [String: Any]
        let payload = Self.handleMessage(message, store: .shared)

        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: payload]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }

    static func handleMessage(
        _ message: [String: Any]?,
        store: SafariExtensionSettingsStore
    ) -> [String: Any] {
        guard let message, let type = message["type"] as? String else {
            return ["ok": false]
        }

        switch type {
        case "get_settings":
            let settings = store.load()
            return [
                "ok": true,
                "settings": settings.dictionaryRepresentation
            ]
        case "save_settings":
            guard let rawSettings = message["settings"] as? [String: Any] else {
                return ["ok": false]
            }
            let saved = store.save(SafariExtensionSettings(dictionary: rawSettings))
            return [
                "ok": true,
                "settings": saved.dictionaryRepresentation
            ]
        default:
            logger.debug("Ignoring unknown native message type: \(type, privacy: .public)")
            return ["ok": false]
        }
    }
}
