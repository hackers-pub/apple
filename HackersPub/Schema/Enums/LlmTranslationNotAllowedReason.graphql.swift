// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) import ApolloAPI

public extension HackersPub {
  nonisolated enum LlmTranslationNotAllowedReason: String, EnumType {
    /// The article's author has opted out of LLM-based translation for this article.
    case disabled = "DISABLED"
    /// The requested target language matches the article's existing language; translation is a no-op.
    case sameLanguage = "SAME_LANGUAGE"
  }

}