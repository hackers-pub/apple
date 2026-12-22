import SwiftUI

/// Picks the language of a note or an article by name.
struct ComposeLanguagePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Binding var selection: String
    var recents = ComposeRecentLanguages()

    @State private var languages: [ComposeLanguage] = []
    @State private var recentLanguages: [ComposeLanguage] = []
    @State private var query = ""

    private var results: [ComposeLanguage] {
        languages.filter { $0.matches(query) }
    }

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            List {
                if !isSearching, !recentLanguages.isEmpty {
                    Section(NSLocalizedString("compose.language.recent", comment: "Recently chosen languages")) {
                        ForEach(recentLanguages) { language in
                            ComposeLanguageRow(
                                language: language,
                                isSelected: language.code == selection,
                                action: { select(language) }
                            )
                        }
                    }
                }
                Section {
                    ForEach(results) { language in
                        ComposeLanguageRow(
                            language: language,
                            isSelected: language.code == selection,
                            action: { select(language) }
                        )
                    }
                }
            }
            .overlay {
                if isSearching, results.isEmpty {
                    ContentUnavailableView.search
                }
            }
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: NSLocalizedString("compose.language.search", comment: "Language search field")
            )
            .autocorrectionDisabled()
            .navigationTitle(NSLocalizedString("compose.language", comment: "Language picker"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NSLocalizedString("common.cancel", comment: "Cancel"), role: .cancel) {
                        dismiss()
                    }
                }
            }
            .onAppear(perform: loadLanguages)
        }
    }

    private func loadLanguages() {
        languages = ComposeLanguageCatalog.languages(in: locale)
        let byCode = Dictionary(uniqueKeysWithValues: languages.map { ($0.code, $0) })
        recentLanguages = recents.codes.compactMap { byCode[$0] }
    }

    private func select(_ language: ComposeLanguage) {
        recents.record(language.code)
        selection = language.code
        dismiss()
    }
}

private struct ComposeLanguageRow: View {
    let language: ComposeLanguage
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading) {
                    Text(language.name)
                    if language.nativeName != language.name {
                        Text(language.nativeName)
                            .font(.footnote)
                            .foregroundStyle(.secondaryText)
                    }
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .foregroundStyle(.primary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
