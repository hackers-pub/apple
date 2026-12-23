import Foundation

/// The article's URL slug. It follows the title until the author writes their own.
struct ArticleSlug: Equatable {
    private(set) var value = ""
    private(set) var isCustom = false

    mutating func titleDidChange(_ title: String) {
        guard !isCustom else { return }
        value = ArticleEditorView.generateSlug(title)
    }

    /// An emptied field goes back to following the title.
    mutating func edit(_ newValue: String) {
        guard newValue != value else { return }
        value = newValue
        isCustom = !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
