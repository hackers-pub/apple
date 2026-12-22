import Foundation

enum ArticleInvalidInputMessage {
    static func localizationKey(for inputPath: String) -> String {
        let components = inputPath
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)

        if components.contains("title") {
            return "article.error.invalidTitle"
        }
        if components.contains("content") {
            return "article.error.invalidContent"
        }
        if components.contains("tags") {
            return "article.error.invalidTags"
        }
        if components.contains("slug") {
            return "article.error.invalidSlug"
        }
        if components.contains("language") {
            return "article.error.invalidLanguage"
        }
        return "article.error.invalidInput"
    }

    static func localizedMessage(for inputPath: String) -> String {
        NSLocalizedString(localizationKey(for: inputPath), comment: "Article invalid input")
    }
}

enum ArticlePhotoAttachErrorMessage {
    static func localizedMessage(for inputPath: String) -> String {
        ArticleInvalidInputMessage.localizedMessage(for: inputPath)
    }
}
