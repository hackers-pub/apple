@preconcurrency import Apollo
import Foundation

struct ComposeLocaleSelection {
    private(set) var selectedLocale: String
    private(set) var wasManuallySelected = false

    mutating func selectManually(_ locale: String) {
        selectedLocale = locale
        wasManuallySelected = true
    }

    mutating func applyAutomaticDetection(_ locale: String?) {
        guard !wasManuallySelected, let locale, !locale.isEmpty else { return }
        selectedLocale = locale
    }
}

struct ComposePreparedPublishSettings {
    let content: String
    let language: String
    let isLanguageManuallySelected: Bool
    let visibility: GraphQLEnum<HackersPub.PostVisibility>
    let quotePolicy: GraphQLEnum<HackersPub.QuotePolicy>
    let revision: ComposeSubmissionRevision

    /// The language to remember for the next note. A detected language is a guess about this text
    /// only, so it never counts.
    func localeToPersist(
        after result: ComposeNoteSubmissionResult,
        successfulRevision: ComposeSubmissionRevision,
        comparedTo persistedLocale: String?
    ) -> String? {
        guard case .success = result, revision == successfulRevision, isLanguageManuallySelected else {
            return nil
        }
        return language == persistedLocale ? nil : language
    }
}

/// Nobody chose a value that the note cannot go without.
struct ComposeMissingSettingError: Error {}

struct ComposePublishSettings {
    private var localeSelection: ComposeLocaleSelection
    /// `nil` until the account's default is known or the author picks one. Never guessed.
    private(set) var visibility: GraphQLEnum<HackersPub.PostVisibility>?
    private(set) var quotePolicy: GraphQLEnum<HackersPub.QuotePolicy>?
    private(set) var isVisibilityManuallySelected = false
    private(set) var isQuotePolicyManuallySelected = false

    var isLanguageManuallySelected: Bool {
        localeSelection.wasManuallySelected
    }

    var language: String {
        localeSelection.selectedLocale
    }

    init(
        language: String,
        visibility: GraphQLEnum<HackersPub.PostVisibility>? = nil,
        quotePolicy: GraphQLEnum<HackersPub.QuotePolicy>? = nil
    ) {
        localeSelection = ComposeLocaleSelection(selectedLocale: language)
        self.visibility = visibility
        self.quotePolicy = quotePolicy
    }

    /// Takes over the account's defaults without touching a choice the author already made.
    mutating func applyDefaults(
        visibility: GraphQLEnum<HackersPub.PostVisibility>,
        quotePolicy: GraphQLEnum<HackersPub.QuotePolicy>
    ) {
        if !isVisibilityManuallySelected, isSupportedCreateNoteVisibility(visibility) {
            self.visibility = visibility
        }
        if !isQuotePolicyManuallySelected, case .case = quotePolicy {
            self.quotePolicy = quotePolicy
        }
    }

    @discardableResult
    mutating func selectLanguage(_ language: String, isBusy: Bool) -> Bool {
        guard !isBusy else { return false }
        localeSelection.selectManually(language)
        return true
    }

    @discardableResult
    mutating func selectVisibility(
        _ visibility: GraphQLEnum<HackersPub.PostVisibility>,
        isBusy: Bool
    ) -> Bool {
        guard !isBusy else { return false }
        self.visibility = visibility
        isVisibilityManuallySelected = true
        return true
    }

    @discardableResult
    mutating func selectQuotePolicy(
        _ quotePolicy: GraphQLEnum<HackersPub.QuotePolicy>,
        isBusy: Bool
    ) -> Bool {
        guard !isBusy else { return false }
        self.quotePolicy = quotePolicy
        isQuotePolicyManuallySelected = true
        return true
    }

    /// The policy a note with `visibility` gets. The server lets nobody else quote a restricted note.
    func effectiveQuotePolicy(
        for visibility: GraphQLEnum<HackersPub.PostVisibility>
    ) -> GraphQLEnum<HackersPub.QuotePolicy>? {
        visibility.allowsQuotes ? quotePolicy : .case(.`self`)
    }

    mutating func applyAutomaticLanguage(_ language: String?, isBusy: Bool) {
        guard !isBusy else { return }
        localeSelection.applyAutomaticDetection(language)
    }

    func prepared(
        content: String,
        effectiveVisibility: GraphQLEnum<HackersPub.PostVisibility>? = nil,
        revision: ComposeSubmissionRevision
    ) throws -> ComposePreparedPublishSettings {
        guard let visibility = effectiveVisibility ?? visibility,
              let quotePolicy = effectiveQuotePolicy(for: visibility)
        else {
            throw ComposeMissingSettingError()
        }
        return ComposePreparedPublishSettings(
            content: content,
            language: language,
            isLanguageManuallySelected: localeSelection.wasManuallySelected,
            visibility: visibility,
            quotePolicy: quotePolicy,
            revision: revision
        )
    }
}

extension GraphQLEnum<HackersPub.PostVisibility> {
    var allowsQuotes: Bool {
        self == .case(.public) || self == .case(.unlisted)
    }
}
