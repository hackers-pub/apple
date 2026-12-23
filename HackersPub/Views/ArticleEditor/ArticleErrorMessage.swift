import Foundation

enum ArticleErrorMessage {
    static func message(for error: any Error) -> String {
        if case let ServiceResponseError.invalidInput(field?) = error {
            return ArticleInvalidInputMessage.localizedMessage(for: field)
        }
        return UserFacingErrorMapper.map(error, context: .articleEditor).localizedDescription
    }
}
